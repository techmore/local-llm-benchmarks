#import "Transfer.h"
#import <CommonCrypto/CommonDigest.h>
#include <chrono>
#include <cstdio>
#include <memory>
#include <stdexcept>
#include <string>
#include <thread>
#include <unistd.h>
#include <sys/mount.h>
#include <vector>

namespace {
std::string digest(const std::vector<unsigned char>& block, size_t length) {
    unsigned char hash[32];
    CC_SHA256(block.data(),static_cast<CC_LONG>(length),hash);
    char text[65]={};
    for (size_t i=0;i<32;i++) snprintf(text+2*i,3,"%02x",hash[i]);
    return text;
}
}

void assembleInkling(NSURL *documents, NSURL *target) {
    NSURL *manifest=[NSBundle.mainBundle URLForResource:@"inkling-chunks" withExtension:@"json"];
    NSDictionary *spec=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfURL:manifest] options:0 error:nil];
    const size_t chunk=[spec[@"chunk"] unsignedIntegerValue];
    const uint64_t total=[spec[@"bytes"] unsignedLongLongValue];
    NSArray<NSString *> *digests=spec[@"digests"];
    if(!chunk || total!=7664593536ULL || digests.count!=(total+chunk-1)/chunk) throw std::runtime_error("invalid chunk manifest");
    NSURL *state=[documents URLByAppendingPathComponent:@"bonsai-transfer.json"];
    auto checkpoint=[&](size_t next) {
        NSData *data=[NSJSONSerialization dataWithJSONObject:@{@"next":@(next),@"count":@(digests.count)} options:0 error:nil];
        if(![data writeToURL:state atomically:YES])throw std::runtime_error("could not save transfer position");
    };
    FILE *handle=fopen(target.fileSystemRepresentation,"r+b");
    if(!handle && [NSFileManager.defaultManager fileExistsAtPath:target.path]) {
        // CoreDevice may create a root-owned, group-readable model file.
        // Copy the interrupted prefix into a file owned by the app, then replace it atomically.
        NSURL *owned=[documents URLByAppendingPathComponent:@"inkling-owned-prefix.tmp"];
        std::unique_ptr<FILE,decltype(&fclose)> source(fopen(target.fileSystemRepresentation,"rb"),fclose);
        std::unique_ptr<FILE,decltype(&fclose)> duplicate(fopen(owned.fileSystemRepresentation,"w+b"),fclose);
        if(!source || !duplicate) throw std::runtime_error("could not copy interrupted prefix");
        std::vector<unsigned char> scratch(1024*1024);
        size_t n;
        while((n=fread(scratch.data(),1,scratch.size(),source.get()))) {
            if(fwrite(scratch.data(),1,n,duplicate.get())!=n)throw std::runtime_error("prefix copy failed");
        }
        if(ferror(source.get()) || fflush(duplicate.get()) || fsync(fileno(duplicate.get())) ||
           rename(owned.fileSystemRepresentation,target.fileSystemRepresentation))throw std::runtime_error("prefix adoption failed");
        handle=duplicate.release();
        rewind(handle);
    }
    if(!handle) handle=fopen(target.fileSystemRepresentation,"w+b");
    if(!handle) throw std::runtime_error("could not open model destination");
    std::unique_ptr<FILE,decltype(&fclose)> output(handle,fclose);
    std::vector<unsigned char> block(chunk);
    uint64_t offset=0;size_t next=0;
    for(;next<digests.count;++next){
        const size_t size=std::min<uint64_t>(chunk,total-offset);
        if(fread(block.data(),1,size,output.get())!=size || digest(block,size)!=digests[next].UTF8String) break;
        offset+=size;
    }
    if(ftruncate(fileno(output.get()),offset) || fseeko(output.get(),offset,SEEK_SET))
        throw std::runtime_error("could not resume model file");
    struct statfs volume={};
    auto freeBytes=[&]() -> uint64_t {
        if(statfs(documents.fileSystemRepresentation,&volume)!=0)throw std::runtime_error("cannot read available phone storage");
        return uint64_t(volume.f_bavail)*volume.f_bsize;
    };
    // Keep working room for the phone and bounded transfer staging.
    const uint64_t reserve=2ULL*1024*1024*1024;
    if(freeBytes()<total-offset+reserve)throw std::runtime_error("insufficient available phone storage for checkpoint plus 2 GiB reserve");
    checkpoint(next);
    while(next<digests.count) {
        @autoreleasepool {
            const size_t size=std::min<uint64_t>(chunk,total-offset);
            auto path=[documents URLByAppendingPathComponent:[NSString stringWithFormat:@"inkling-part-%03zu",next]];
            auto deadline=std::chrono::steady_clock::now()+std::chrono::minutes(10);
            bool ready=false;
            while(std::chrono::steady_clock::now()<deadline) {
                auto attrs=[NSFileManager.defaultManager attributesOfItemAtPath:path.path error:nil];
                if([attrs[NSFileSize] unsignedLongLongValue]==size) {
                    std::unique_ptr<FILE,decltype(&fclose)> part(fopen(path.fileSystemRepresentation,"rb"),fclose);
                    if(part && fread(block.data(),1,size,part.get())==size && digest(block,size)==digests[next].UTF8String) {ready=true;break;}
                }
                std::this_thread::sleep_for(std::chrono::milliseconds(250));
            }
            if(!ready) throw std::runtime_error("transfer wait expired");
            if(freeBytes()<size+reserve)throw std::runtime_error("phone storage reserve reached");
            if(fwrite(block.data(),1,size,output.get())!=size || fflush(output.get()) || fsync(fileno(output.get())))
                throw std::runtime_error("chunk append failed");
            [NSFileManager.defaultManager removeItemAtURL:path error:nil];
            offset+=size;
            checkpoint(++next);
        }
    }
}
