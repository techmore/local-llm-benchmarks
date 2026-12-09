// Weight pinning for Inkling GGUFs read through mmap.
// Pins the dense tensors and keeps an LRU set of routed experts resident with mlock on a second
// shared mapping of the same file. Pages are shared through the file's cache, so llama.cpp's own
// mapping sees them resident. Expert choices arrive from llama.cpp's graph callback (ffn_moe_topk-<visit>).
#pragma once
#import <Foundation/Foundation.h>
#include <sys/mman.h>
#include <sys/resource.h>
#include <fcntl.h>
#include <unistd.h>
#include <cerrno>
#include <cstdint>
#include <cstring>
#include <list>
#include <mutex>
#include <string>
#include <unordered_map>
#include <vector>
#if __has_include(<llama/ggml.h>)
#import <llama/ggml.h>
#import <llama/ggml-backend.h>
#else
#include "ggml.h"
#include "ggml-backend.h"
#endif

extern "C" int proc_pid_rusage(int pid, int flavor, void *buffer);

struct IoCounters { uint64_t diskRead = 0, pageins = 0; long majorFaults = 0; };
static inline IoCounters readIo() {
    IoCounters c;
    struct rusage_info_v4 ri = {};
    if (proc_pid_rusage(getpid(), RUSAGE_INFO_V4, &ri) == 0) { c.diskRead = ri.ri_diskio_bytesread; c.pageins = ri.ri_pageins; }
    struct rusage ru = {};
    if (getrusage(RUSAGE_SELF, &ru) == 0) c.majorFaults = ru.ru_majflt;
    return c;
}

struct WeightPin {
    struct Slice { uint64_t offset, bytes; };
    std::vector<Slice> dense;
    std::vector<std::vector<Slice>> expertBase;   // per physical layer: tensor base + bytes per expert
    int loopStart = 6, loopEnd = 18, loopCount = 3, nExperts = 128;
    int fd = -1; uint8_t *base = nullptr; size_t length = 0, page = (size_t)getpagesize();
    // stats
    uint64_t densePinned = 0, denseFailed = 0; int firstErrno = 0;
    int readahead = 0;                 // 1 = madvise(WILLNEED) on the mapping, 2 = fcntl(F_RDADVISE) on the file
    uint64_t advisedBytes = 0, advises = 0; double adviseSeconds = 0;
    uint64_t capacity = 0, used = 0, hits = 0, misses = 0, evictions = 0, lockFailures = 0;
    double lockSeconds = 0;
    std::list<int> lru; std::unordered_map<int, std::list<int>::iterator> where;
    std::mutex mutex;

    bool open(const char *path, NSURL *layoutURL) {
        NSData *data = [NSData dataWithContentsOfURL:layoutURL];
        NSDictionary *j = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if (!j) return false;
        for (NSArray *r in j[@"dense"]) dense.push_back({[r[0] unsignedLongLongValue], [r[1] unsignedLongLongValue]});
        NSDictionary *ex = j[@"experts"];
        expertBase.resize(ex.count);
        for (NSString *k in ex) for (NSArray *r in ex[k]) expertBase[k.intValue].push_back({[r[0] unsignedLongLongValue], [r[1] unsignedLongLongValue]});
        fd = ::open(path, O_RDONLY);
        if (fd < 0) return false;
        length = (size_t)[j[@"bytes"] unsignedLongLongValue];
        void *m = mmap(nullptr, length, PROT_READ, MAP_SHARED, fd, 0);
        if (m == MAP_FAILED) { firstErrno = errno; return false; }
        base = (uint8_t *)m; return true;
    }
    ~WeightPin() { if (base) munmap(base, length); if (fd >= 0) close(fd); }

    // Lock only whole pages inside [off, off+n) so neighbouring experts never share a locked page.
    bool lockRange(uint64_t off, uint64_t n, bool lock, uint64_t *done = nullptr) {
        uint64_t a = (off + page - 1) / page * page, b = (off + n) / page * page;
        if (b <= a) return true;
        int r = lock ? mlock(base + a, b - a) : munlock(base + a, b - a);
        if (r != 0) { if (!firstErrno) firstErrno = errno; return false; }
        if (done) *done += b - a;
        return true;
    }
    void pinDense() {
        for (auto &s : dense) { madvise(base + s.offset / page * page, s.bytes, MADV_WILLNEED); }
        for (auto &s : dense) { if (!lockRange(s.offset, s.bytes, true, &densePinned)) denseFailed += s.bytes; }
    }
    int physical(int visit) const {
        const int span = loopEnd - loopStart, loopVisits = span * loopCount;
        if (visit < loopStart) return visit;
        if (visit < loopStart + loopVisits) return loopStart + (visit - loopStart) % span;
        return visit - loopVisits + span;
    }
    uint64_t expertBytes(int layer) const { uint64_t t = 0; for (auto &s : expertBase[layer]) t += s.bytes; return t; }
    bool lockExpert(int layer, int e, bool lock) {
        bool ok = true;
        for (auto &s : expertBase[layer]) ok &= lockRange(s.offset + (uint64_t)e * s.bytes, s.bytes, lock);
        return ok;
    }
    void touch(int layer, int e) {
        const int key = layer * nExperts + e;
        auto it = where.find(key);
        if (it != where.end()) { lru.splice(lru.begin(), lru, it->second); hits++; return; }
        misses++;
        if (capacity == 0) return;
        const uint64_t need = expertBytes(layer);
        while (used + need > capacity && !lru.empty()) {
            int old = lru.back(); lru.pop_back(); where.erase(old);
            lockExpert(old / nExperts, old % nExperts, false); used -= expertBytes(old / nExperts); evictions++;
        }
        const double t0 = CFAbsoluteTimeGetCurrent();
        if (!lockExpert(layer, e, true)) { lockFailures++; lockExpert(layer, e, false); return; }
        lockSeconds += CFAbsoluteTimeGetCurrent() - t0;
        lru.push_front(key); where[key] = lru.begin(); used += need;
    }
    // Ask the OS to start reading every slice of the chosen experts now, all at once, before the matmul faults them in.
    void advise(int layer, int e) {
        const double t0 = CFAbsoluteTimeGetCurrent();
        for (auto &s : expertBase[layer]) {
            const uint64_t off = s.offset + (uint64_t)e * s.bytes;
            if (readahead == 1) {
                const uint64_t a = off / page * page;
                madvise(base + a, (size_t)(off + s.bytes - a), MADV_WILLNEED);
            } else {
                struct radvisory ra; ra.ra_offset = (off_t)off; ra.ra_count = (int)s.bytes;
                if (fcntl(fd, F_RDADVISE, &ra) != 0 && !firstErrno) firstErrno = errno;
            }
            advisedBytes += s.bytes; advises++;
        }
        adviseSeconds += CFAbsoluteTimeGetCurrent() - t0;
    }
    // ggml graph callback: watch only the expert-choice tensors.
    static bool callback(ggml_tensor *t, bool ask, void *user) {
        if (strncmp(t->name, "ffn_moe_topk-", 13) != 0) return ask ? false : true;
        if (ask) return true;
        auto *self = static_cast<WeightPin *>(user);
        const int visit = atoi(t->name + 13), layer = self->physical(visit);
        std::vector<int32_t> ids(ggml_nelements(t));
        ggml_backend_tensor_get(t, ids.data(), 0, ids.size() * sizeof(int32_t));
        std::lock_guard<std::mutex> g(self->mutex);
        std::vector<bool> seen(self->nExperts, false);
        for (int32_t e : ids) if (e >= 0 && e < self->nExperts && !seen[e]) { seen[e] = true; if (self->readahead) self->advise(layer, e); else self->touch(layer, e); }
        return true;
    }
    NSDictionary *row() {
        std::lock_guard<std::mutex> g(mutex);
        return @{@"densePinnedBytes":@(densePinned), @"denseFailedBytes":@(denseFailed), @"capacityBytes":@(capacity),
                 @"cachedBytes":@(used), @"hits":@(hits), @"misses":@(misses), @"evictions":@(evictions),
                 @"lockFailures":@(lockFailures), @"readahead":@(readahead), @"advisedBytes":@(advisedBytes), @"advises":@(advises), @"adviseSeconds":@(adviseSeconds), @"lockSeconds":@(lockSeconds), @"firstErrno":@(firstErrno)};
    }
};
