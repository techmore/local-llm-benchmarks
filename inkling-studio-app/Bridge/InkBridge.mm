#import "InkBridge.h"
#import <TargetConditionals.h>
#import <mach/mach.h>
#if TARGET_OS_IOS
#import <os/proc.h>
#endif
#import <llama/llama.h>
#include "ink_engine.h"
#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <memory>
#include <numeric>
#include <random>
#include <string>
#include <vector>

static double nowS() { return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count(); }
static uint64_t footprint() {
    task_vm_info_data_t t = {}; mach_msg_type_number_t c = TASK_VM_INFO_COUNT;
    return task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&t, &c) == KERN_SUCCESS ? t.phys_footprint : 0;
}
static NSError *err(NSString *m) { return [NSError errorWithDomain:@"Ink" code:1 userInfo:@{NSLocalizedDescriptionKey: m}]; }

// Number of leading bytes of s that form complete UTF-8 characters.
static size_t utf8Complete(const std::string &s) {
    size_t n = s.size(), i = n;
    for (int back = 0; back < 4 && i > 0; ++back) {
        unsigned char c = (unsigned char)s[i - 1];
        if ((c & 0xC0) == 0x80) { --i; continue; }
        size_t need = c < 0x80 ? 1 : (c >> 5) == 6 ? 2 : (c >> 4) == 14 ? 3 : (c >> 3) == 30 ? 4 : 1;
        return (n - (i - 1)) >= need ? n : i - 1;
    }
    return n;
}

@implementation InkConfig
- (instancetype)init {
    if ((self = [super init])) {
        _modelPath = @""; _shaderDir = @""; _backend = InkBackendSmol; _contextSize = 4096;
        _cacheMiB = 2048; _ioThreads = 4; _ubatch = 64; _mlock = NO; _threads = 4; _batch = 32;
    }
    return self;
}
@end

@implementation InkTurnResult
- (instancetype)init {
    if ((self = [super init])) { _finishReason = @""; _answer = @""; _thinking = @""; _firstAnswerSeconds = -1; }
    return self;
}
@end

// ---- backends --------------------------------------------------------------------------------
struct Backend {
    virtual ~Backend() {}
    virtual const float *eval(const int32_t *t, int n, bool logits) = 0;
    virtual void reset() = 0;
    virtual int nVocab() = 0;
    virtual ink::Stats stats() { return {}; }
};

struct SmolBackend : Backend {
    ink::Engine eng;
    const float *eval(const int32_t *t, int n, bool logits) override { return eng.eval(t, n, logits); }
    void reset() override { eng.reset(); }
    int nVocab() override { return eng.n_vocab(); }
    ink::Stats stats() override { return eng.stats(); }
};

struct LlamaBackend : Backend {
    llama_model *model = nullptr; llama_context *ctx = nullptr; int batch = 32;
    ~LlamaBackend() override { if (ctx) llama_free(ctx); if (model) llama_model_free(model); }
    const float *eval(const int32_t *t, int n, bool logits) override {
        for (int i = 0; i < n; i += batch) {
            int len = std::min(batch, n - i);
            if (llama_decode(ctx, llama_batch_get_one(const_cast<int32_t *>(t + i), len)) != 0) return nullptr;
        }
        return logits ? llama_get_logits_ith(ctx, -1) : nullptr;
    }
    void reset() override { llama_memory_clear(llama_get_memory(ctx), true); }
    int nVocab() override { return llama_vocab_n_tokens(llama_model_get_vocab(model)); }
};

@implementation InkRunner {
    std::unique_ptr<Backend> _be;
    llama_model *_vocabModel;   // tokenizer source (vocab-only for smol; the full model for llama.cpp)
    const llama_vocab *_vocab;
    std::vector<int32_t> _cached;   // every token fed into the context, in order
    std::string _pendingClose;      // tags owed to the transcript after an interrupted turn
    std::atomic<bool> _cancel;
    int _tThinking, _tText, _tEnd, _tEndSampling, _tModel, _tUser, _tSystem;
    BOOL _chatml; int _tThinkEnd;   // ChatML models: <think> ... </think>, turns end with <|im_end|>
    NSInteger _ctx;
    int _slice;
    double _load;
    NSString *_name;
}

static int singleToken(const llama_vocab *v, const char *s) {
    int32_t ids[8]; int n = llama_tokenize(v, s, (int)strlen(s), ids, 8, false, true);
    return n == 1 ? ids[0] : -1;
}

- (std::vector<int32_t>)tokens:(const std::string &)s {
    std::vector<int32_t> ids(s.size() + 16);
    int n = llama_tokenize(_vocab, s.c_str(), (int)s.size(), ids.data(), (int)ids.size(), false, true);
    if (n < 0) { ids.resize(-n); n = llama_tokenize(_vocab, s.c_str(), (int)s.size(), ids.data(), (int)ids.size(), false, true); }
    ids.resize(std::max(n, 0));
    return ids;
}

- (nullable instancetype)initWithConfig:(InkConfig *)c error:(NSError **)error {
    if (!(self = [super init])) return nil;
    static dispatch_once_t once; dispatch_once(&once, ^{
        llama_backend_init();
        llama_log_set([](ggml_log_level, const char *, void *) {}, nullptr);
    });
    _cancel = false; _ctx = c.contextSize;
    _slice = (int)std::max<NSInteger>(64, c.backend == InkBackendSmol ? c.ubatch : c.batch);
    double t0 = nowS();
    const std::string path = c.modelPath.UTF8String;
    if (c.backend == InkBackendSmol) {
        auto mp = llama_model_default_params(); mp.vocab_only = true;
        _vocabModel = llama_model_load_from_file(path.c_str(), mp);
        if (!_vocabModel) { if (error) *error = err(@"Could not read the model's vocabulary"); return nil; }
        auto sb = std::make_unique<SmolBackend>();
        ink::Options o; o.model = path; o.shader_dir = c.shaderDir.UTF8String; o.n_ctx = (int)c.contextSize;
        o.ubatch = (int)c.ubatch; o.cache_mib = (size_t)c.cacheMiB; o.io_threads = (int)c.ioThreads; o.mlock = c.mlock; o.verbose = false;
        std::string e;
        if (!sb->eng.init(o, e)) { if (error) *error = err([NSString stringWithFormat:@"smol-metal did not start: %s", e.c_str()]); return nil; }
        _be = std::move(sb);
        _name = [NSString stringWithFormat:@"smol-metal · cache %ld MiB%@", (long)c.cacheMiB, c.mlock ? @" locked" : @""];
    } else {
        auto lb = std::make_unique<LlamaBackend>();
        auto mp = llama_model_default_params();
#if TARGET_OS_IOS
        mp.n_gpu_layers = 0;
#else
        mp.n_gpu_layers = 99;
#endif
        mp.load_mode = LLAMA_LOAD_MODE_MMAP;
        lb->model = llama_model_load_from_file(path.c_str(), mp);
        if (!lb->model) { if (error) *error = err(@"llama.cpp could not open the model"); return nil; }
        auto cp = llama_context_default_params();
        cp.n_ctx = (uint32_t)c.contextSize; cp.n_batch = (uint32_t)c.batch; cp.n_ubatch = (uint32_t)c.batch;
        cp.n_threads = (int)c.threads; cp.n_threads_batch = (int)c.threads;
#if TARGET_OS_IOS
        cp.offload_kqv = false; cp.op_offload = false;
#endif
        lb->ctx = llama_init_from_model(lb->model, cp);
        if (!lb->ctx) { if (error) *error = err(@"llama.cpp could not create a context"); return nil; }
        lb->batch = (int)c.batch;
        _vocabModel = nullptr;
        _vocab = llama_model_get_vocab(lb->model);
        _be = std::move(lb);
        _name = [NSString stringWithFormat:@"llama.cpp · %ld threads", (long)c.threads];
    }
    if (_vocabModel) _vocab = llama_model_get_vocab(_vocabModel);
    _tThinking = singleToken(_vocab, "<|content_thinking|>");
    _tText = singleToken(_vocab, "<|content_text|>");
    _tEnd = singleToken(_vocab, "<|end_message|>");
    _tEndSampling = singleToken(_vocab, "<|content_model_end_sampling|>");
    _tModel = singleToken(_vocab, "<|message_model|>");
    _tUser = singleToken(_vocab, "<|message_user|>");
    _tSystem = singleToken(_vocab, "<|message_system|>");
    _chatml = c.chatFormat == 1;
    _tThinkEnd = -1;
    if (_chatml) {
        _tThinking = singleToken(_vocab, "<think>");
        _tThinkEnd = singleToken(_vocab, "</think>");
        _tEnd = singleToken(_vocab, "<|im_end|>");
        _tUser = _tSystem = singleToken(_vocab, "<|im_start|>");
        _tText = _tEndSampling = _tModel = -1;
    }
    _load = nowS() - t0;
    return self;
}

- (void)dealloc { _be.reset(); if (_vocabModel) llama_model_free(_vocabModel); }
- (double)loadSeconds { return _load; }
- (NSString *)engineName { return _name; }
- (NSInteger)position { return (NSInteger)_cached.size(); }
- (NSInteger)contextSize { return _ctx; }
- (void)cancel { _cancel = true; }
- (void)reset { _be->reset(); _cached.clear(); _pendingClose.clear(); }

+ (uint64_t)footprintBytes { return footprint(); }
+ (uint64_t)availableBytes {
#if TARGET_OS_IOS
    return os_proc_available_memory();
#else
    vm_statistics64_data_t s; mach_msg_type_number_t n = HOST_VM_INFO64_COUNT;
    if (host_statistics64(mach_host_self(), HOST_VM_INFO64, (host_info64_t)&s, &n) != KERN_SUCCESS) return 0;
    return (uint64_t)(s.free_count + s.inactive_count + s.purgeable_count) * vm_page_size;
#endif
}

static int sampleToken(const float *lg, int n, double temp, std::mt19937_64 &rng) {
    if (temp <= 0) return (int)(std::max_element(lg, lg + n) - lg);
    const int K = 40;
    std::vector<int> idx(n); std::iota(idx.begin(), idx.end(), 0);
    std::partial_sort(idx.begin(), idx.begin() + K, idx.end(), [&](int a, int b) { return lg[a] > lg[b]; });
    double mx = lg[idx[0]], sum = 0; std::vector<double> p(K);
    for (int i = 0; i < K; ++i) { p[i] = std::exp((lg[idx[i]] - mx) / temp); sum += p[i]; }
    double cum = 0; int keep = K;   // top-p 0.95
    for (int i = 0; i < K; ++i) { cum += p[i] / sum; if (cum >= 0.95) { keep = i + 1; break; } }
    std::discrete_distribution<int> d(p.begin(), p.begin() + keep);
    return idx[d(rng)];
}

static bool repeating(const std::vector<int32_t> &t) {
    const size_t n = t.size();
    for (size_t p = 1; p <= 24; ++p) {
        const size_t reps = p == 1 ? 24 : p < 6 ? 8 : 4, need = p * reps;
        if (n < need) continue;
        bool same = true;
        for (size_t i = n - need; i + p < n && same; ++i) same = t[i] == t[i + p];
        if (same) return true;
    }
    return false;
}

- (InkTurnResult *)runPrompt:(NSString *)prompt append:(BOOL)append maxTokens:(NSInteger)maxTokens thinkBudget:(NSInteger)thinkBudget
                 temperature:(double)temperature seed:(uint64_t)seed onPiece:(InkPieceHandler)onPiece onPrefill:(InkPrefillHandler)onPrefill {
    InkTurnResult *r = [InkTurnResult new];
    _cancel = false;
    std::string text = prompt.UTF8String;
    if (!append) { [self reset]; }
    else if (!_pendingClose.empty()) { text = _pendingClose + text; }
    _pendingClose.clear();
    std::vector<int32_t> ids = [self tokens:text];
    r.reusedTokens = (NSInteger)_cached.size();
    r.promptTokens = (NSInteger)ids.size();
    if ((NSInteger)(_cached.size() + ids.size() + 8) >= _ctx) { r.finishReason = @"context full"; return r; }
    const int nv = _be->nVocab();
    const double t0 = nowS();
    uint64_t peak = footprint();
    const ink::Stats s0 = _be->stats();
    const float *lg = nullptr;
    // Read the prompt in slices so the screen can show progress.
    const int slice = _slice;
    for (size_t i = 0; i < ids.size(); i += slice) {
        const int len = (int)std::min<size_t>(slice, ids.size() - i);
        const bool last = i + len >= ids.size();
        lg = _be->eval(ids.data() + i, len, last);
        _cached.insert(_cached.end(), ids.begin() + i, ids.begin() + i + len);
        if (onPrefill) onPrefill((NSInteger)(i + len), (NSInteger)ids.size());
        if (_cancel) { r.finishReason = @"cancelled"; _pendingClose.clear(); [self reset]; return r; }
    }
    if (!lg) { r.finishReason = @"engine error"; [self reset]; return r; }
    r.prefillSeconds = nowS() - t0;
    peak = std::max(peak, footprint());

    enum Ch { None, Think, Answer } ch = None;
    if (!ids.empty() && ids.back() == _tText) ch = Answer;
    if (_chatml) {   // the prompt opened <think> (thinking on) or closed it (thinking off)
        ch = Answer;
        for (auto it = ids.rbegin(); it != ids.rend(); ++it) {
            if (*it == _tThinkEnd) break;
            if (*it == _tThinking) { ch = Think; break; }
        }
    }
    std::mt19937_64 rng(seed);
    std::string answer, thinking, pending;
    std::vector<int32_t> gen;
    NSInteger nThink = 0, nAnswer = 0;
    const double d0 = nowS();
    NSString *finish = @"length";
    auto flush = [&](Ch c, bool all) {
        size_t ready = all ? pending.size() : utf8Complete(pending);
        if (!ready) return;
        std::string out = pending.substr(0, ready); pending.erase(0, ready);
        NSString *piece = [[NSString alloc] initWithBytes:out.data() length:out.size() encoding:NSUTF8StringEncoding];
        if (!piece) return;
        if (c == Think) thinking += out; else answer += out;
        if (c == Answer && r.firstAnswerSeconds < 0 && [piece stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length)
            r.firstAnswerSeconds = nowS() - t0;
        if (onPiece) onPiece(piece, c == Think ? InkChannelThinking : InkChannelAnswer, (NSInteger)gen.size(), nThink);
    };
    double engineS = 0;   // time inside the engine during decode; the rest is sampling, parsing and callbacks
    auto feed = [&](const int32_t *t, int n) -> bool {
        const double e0 = nowS();
        lg = _be->eval(t, n, true);
        engineS += nowS() - e0;
        _cached.insert(_cached.end(), t, t + n);
        peak = std::max(peak, footprint());
        return lg != nullptr;
    };
    bool clean = false;
    for (NSInteger k = 0; k < maxTokens; ++k) {
        if (_cancel) { finish = @"cancelled"; break; }
        if ((NSInteger)_cached.size() + 4 >= _ctx) { finish = @"context full"; break; }
        const int32_t id = sampleToken(lg, nv, temperature, rng);
        gen.push_back(id);
        if (_chatml && id == _tEnd) {
            flush(ch, true);
            std::vector<int32_t> tail = [self tokens:"<|im_end|>\n"];
            feed(tail.data(), (int)tail.size()); finish = @"stop"; clean = true; break;
        }
        if (id == _tEndSampling) { flush(ch, true); feed(&id, 1); finish = @"stop"; clean = true; break; }
        if (llama_vocab_is_eog(_vocab, id)) { flush(ch, true); finish = @"stop"; break; }
        if (id == _tUser || id == _tSystem) { flush(ch, true); finish = @"stop"; break; }
        if (id == _tEnd && ch == Answer && nAnswer > 0) {
            // The answer message is complete. Close the turn the way the template writes it and stop,
            // rather than letting the model open a second answer message.
            flush(ch, true);
            const int32_t tail[2] = {id, _tEndSampling};
            feed(tail, 2); finish = @"stop"; clean = true; break;
        }
        if (id == _tThinking) { flush(ch, true); ch = Think; }
        else if (_chatml && id == _tThinkEnd) { flush(ch, true); ch = Answer; }
        else if (id == _tText) { flush(ch, true); ch = Answer; }
        else if (id == _tEnd || id == _tModel || llama_vocab_is_control(_vocab, id)) { flush(ch, true); if (id == _tEnd) ch = None; }
        else {
            char buf[256]; int l = llama_token_to_piece(_vocab, id, buf, sizeof buf, 0, false);
            if (l > 0) pending.append(buf, l);
            Ch c = ch == Think ? Think : Answer;
            if (c == Think) nThink++; else nAnswer++;
            flush(c, false);
        }
        if (!feed(&id, 1)) { finish = @"engine error"; break; }
        if (thinkBudget > 0 && ch == Think && nThink >= thinkBudget) {
            // Budget spent: close thinking and open the answer, as the chat template writes them.
            flush(ch, true);
            std::vector<int32_t> close = [self tokens:_chatml ? "\n</think>\n\n" : "<|end_message|><|message_model|><|content_text|>"];
            if (!feed(close.data(), (int)close.size())) { finish = @"engine error"; break; }
            ch = Answer; r.thinkingCut = YES;
            if (onPiece) onPiece(@"", InkChannelAnswer, (NSInteger)gen.size(), nThink);
        }
        if (gen.size() >= 48 && repeating(gen)) { finish = @"loop"; break; }
    }
    flush(ch, true);
    if (!clean) _pendingClose = _chatml ? "<|im_end|>\n" : "<|end_message|><|content_model_end_sampling|>";
    const ink::Stats s1 = _be->stats();
    r.decodeSeconds = nowS() - d0;
    r.generatedTokens = (NSInteger)gen.size();
    r.thinkingTokens = nThink; r.answerTokens = nAnswer;
    r.finishReason = finish;
    r.answer = [[NSString alloc] initWithBytes:answer.data() length:answer.size() encoding:NSUTF8StringEncoding] ?: @"";
    r.thinking = [[NSString alloc] initWithBytes:thinking.data() length:thinking.size() encoding:NSUTF8StringEncoding] ?: @"";
    r.cacheHits = s1.hits - s0.hits; r.cacheMisses = s1.misses - s0.misses; r.bytesRead = s1.bytes_read - s0.bytes_read;
    r.engineSeconds = engineS;
    r.peakFootprint = peak;
    return r;
}
@end
