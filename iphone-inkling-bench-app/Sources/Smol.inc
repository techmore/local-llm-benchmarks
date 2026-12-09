// smol-metal mode: smol-metal's Inkling engine (resident dense weights on the GPU, experts streamed by MTLIOCommandQueue
// into an owned aged-LFU cache). llama.cpp only tokenizes (vocab-only load).
#include "ink_engine.h"
static void smolRun(NSURL *file) {
    const int maxTokens=envInt(@"INKLING_TOKENS",48), cacheMB=envInt(@"INKLING_SMOL_CACHE",1024), io=envInt(@"INKLING_SMOL_IO",4), ub=envInt(@"INKLING_SMOL_UB",64);
    const bool lock=envInt(@"INKLING_SMOL_MLOCK",1)!=0;
    double start=now();
    if(heatClass()!=0) setStage(@"Waiting for the phone to be cool");
    while(heatClass()!=0 && now()-start<900)std::this_thread::sleep_for(std::chrono::milliseconds(250));
    if(heatClass()!=0)throw std::runtime_error("NominalPreflightTimeout");
    auto mp=llama_model_default_params(); mp.vocab_only=true;
    std::unique_ptr<llama_model,decltype(&llama_model_free)> vm(llama_model_load_from_file(file.fileSystemRepresentation,mp),llama_model_free);
    if(!vm)throw std::runtime_error("VocabOpenFailed");
    const llama_vocab *v=llama_model_get_vocab(vm.get());
    setStage(@"Loading smol-metal engine");
    ink::Options o; o.model=file.fileSystemRepresentation; o.shader_dir=[NSBundle.mainBundle.resourcePath stringByAppendingPathComponent:@"SmolShaders"].UTF8String;
    o.n_ctx=1024; o.ubatch=ub; o.cache_mib=(size_t)cacheMB; o.io_threads=io; o.mlock=lock; o.verbose=true;
    logEvent(@"runStart",@{@"engine":@"smol-metal",@"cacheMB":@(cacheMB),@"ioThreads":@(io),@"ubatch":@(ub),@"mlock":@(lock),@"tokens":@(maxTokens),@"inkEnv":[[NSProcessInfo.processInfo.environment keysOfEntriesPassingTest:^BOOL(NSString*k,id,BOOL*){return [k hasPrefix:@"INK_"];}].allObjects componentsJoinedByString:@","]?:@"",
        @"footprint":@(footprint()),@"available":@(os_proc_available_memory()),@"thermal":@(heatClass()),@"battery":@(UIDevice.currentDevice.batteryLevel),@"power":@(UIDevice.currentDevice.batteryState)});
    IoCounters io0=readIo(); double t0=now();
    ink::Engine eng; std::string err;
    if(!eng.init(o,err))throw std::runtime_error("SmolInit: "+err);
    logEvent(@"loaded",@{@"loadSeconds":@(now()-t0),@"loadDiskRead":@(readIo().diskRead-io0.diskRead),@"footprint":@(footprint()),@"available":@(os_proc_available_memory()),@"thermal":@(heatClass())});
    const std::string prompt="<|message_system|><|content_text|>Thinking effort level: 0<|end_message|><|message_user|><|content_text|>Explain how a refrigerator moves heat out of its interior, step by step, for a curious teenager.<|end_message|><|message_model|><|content_text|>";
    Tokens ids=inkTokens(v,prompt); std::vector<int32_t> ii(ids.begin(),ids.end());
    IoCounters a=readIo(); double s=now(); std::string text; int gen=0; std::string finish="length"; double prefill=-1; IoCounters afterPrefill{};
    uint64_t peak=footprint(); int hot=0;
    try{
        livePromptTotal=(int)ii.size();liveMax=maxTokens;liveReadStart=now();liveRead=0;
        const float *lg=eng.eval(ii.data(),(int)ii.size(),true);
        liveRead=-1;liveWriteStart=now();liveTokens=0;
        prefill=now()-s; afterPrefill=readIo();
        const ink::Stats st0=eng.stats();
        logEvent(@"prefill",@{@"tokens":@(ii.size()),@"seconds":@(prefill),@"diskRead":@(afterPrefill.diskRead-a.diskRead),@"hits":@(st0.hits),@"misses":@(st0.misses),
            @"bytesRead":@(st0.bytes_read),@"footprint":@(footprint()),@"thermal":@(heatClass())});
        s=now();
        for(;gen<maxTokens;gen++){
            int id=(int)(std::max_element(lg,lg+eng.n_vocab())-lg);
            if(llama_vocab_is_eog(v,id)||id==200010){finish="eos";break;}
            char buf[256];int l=llama_token_to_piece(v,id,buf,sizeof buf,0,false);if(l>0)text.append(buf,l);
            liveTokens=gen+1; update(ns(text)?:@"");
            peak=std::max<uint64_t>(peak,footprint());
            if(heatClass()>=3){finish="Critical";break;}
            if(heatClass()>=2)hot++;
            lg=eng.step(id,true);
        }
    }catch(const std::exception &e){finish=e.what();}
    double dec=now()-s; IoCounters z=readIo(); const ink::Stats st=eng.stats();
    logEvent(@"result",@{@"engine":@"smol-metal",@"finish":ns(finish),@"promptTokens":@(ii.size()),@"prefillSeconds":@(prefill),@"generated":@(gen),@"decodeSeconds":@(dec),
        @"decodeTps":@(gen>0?gen/dec:0),@"decodeDiskRead":@(prefill>=0?z.diskRead-afterPrefill.diskRead:0),@"text":ns(text)?:@"",
        @"hits":@(st.hits),@"misses":@(st.misses),@"hitRate":@(st.hits+st.misses?(double)st.hits/(st.hits+st.misses):0),@"bytesRead":@(st.bytes_read),
        @"tRead":@(st.t_read),@"tWait":@(st.t_wait),@"tGpu":@(st.t_gpu),@"seriousTokens":@(hot),
        @"peakFootprint":@(peak),@"footprint":@(footprint()),@"available":@(os_proc_available_memory()),@"thermal":@(heatClass())});
    eng.report();
    logEvent(@"end",@{@"status":finish=="length"||finish=="eos"?@"finished":@"stopped",@"reason":ns(finish)});
}
