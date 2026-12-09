// Speed mode: one fixed prompt, answer prefilled, fixed decode length; optional weight pinning and expert cache.
#include "Pin.h"
static void speedRun(NSURL *file) {
    const int threads=benchThreads(), batch=benchBatch(), maxTokens=envInt(@"INKLING_TOKENS",48);
    const uint64_t cacheMB=(uint64_t)envInt(@"INKLING_CACHE_MB",0);
    const bool pinDense=[NSProcessInfo.processInfo.environment[@"INKLING_PIN"] isEqualToString:@"1"];
    double start=now();
    if(heatClass()!=0) setStage(@"Waiting for the phone to be cool");
    while(heatClass()!=0 && now()-start<900)std::this_thread::sleep_for(std::chrono::milliseconds(250));
    if(heatClass()!=0)throw std::runtime_error("NominalPreflightTimeout");
    WeightPin pin; pin.capacity=cacheMB<<20; pin.readahead=envInt(@"INKLING_READAHEAD",0);
    if(!pin.open(file.fileSystemRepresentation,[NSBundle.mainBundle URLForResource:@"bonsai-layout" withExtension:@"json"]))throw std::runtime_error("layout or map failed");
    IoCounters io0=readIo(); double t0=now();
    if(pinDense||cacheMB) pin.pinDense();
    logEvent(@"runStart",@{@"threads":@(threads),@"batch":@(batch),@"tokens":@(maxTokens),@"cacheMB":@(cacheMB),@"readahead":@(pin.readahead),@"pinDense":@(pinDense||cacheMB),
        @"pinSeconds":@(now()-t0),@"pinDiskRead":@(readIo().diskRead-io0.diskRead),@"pin":pin.row(),@"footprint":@(footprint()),
        @"available":@(os_proc_available_memory()),@"thermal":@(heatClass()),@"battery":@(UIDevice.currentDevice.batteryLevel),@"power":@(UIDevice.currentDevice.batteryState)});
    double openStart=now();
    auto mp=llama_model_default_params();
    mp.n_gpu_layers=0;mp.load_mode=LLAMA_LOAD_MODE_MMAP;mp.lazy_mode=LLAMA_LAZY_MODE_ON;mp.use_extra_bufts=false;
    std::unique_ptr<llama_model,decltype(&llama_model_free)> model(llama_model_load_from_file(file.fileSystemRepresentation,mp),llama_model_free);
    if(!model)throw std::runtime_error("ModelOpenFailed");
    auto cp=llama_context_default_params();cp.n_ctx=512;cp.n_batch=batch;cp.n_ubatch=batch;cp.n_threads=threads;cp.n_threads_batch=threads;cp.offload_kqv=false;cp.op_offload=false;
    if(cacheMB||pin.readahead){cp.cb_eval=WeightPin::callback;cp.cb_eval_user_data=&pin;}
    std::unique_ptr<llama_context,decltype(&llama_free)> ctx(llama_init_from_model(model.get(),cp),llama_free);
    if(!ctx)throw std::runtime_error("ContextOpenFailed");
    const llama_vocab *v=llama_model_get_vocab(model.get());
    logEvent(@"loaded",@{@"loadSeconds":@(now()-openStart),@"footprint":@(footprint()),@"available":@(os_proc_available_memory())});
    const std::string prompt="<|message_system|><|content_text|>Thinking effort level: 0<|end_message|><|message_user|><|content_text|>Explain how a refrigerator moves heat out of its interior, step by step, for a curious teenager.<|end_message|><|message_model|><|content_text|>";
    Tokens ids=inkTokens(v,prompt);
    StageGuard guard;
    llama_set_abort_callback(ctx.get(),StageGuard::abort,&guard);
    auto decode=[&](llama_token *p,int n){
        if(llama_decode(ctx.get(),llama_batch_get_one(p,n))!=0){auto r=guard.reason();throw std::runtime_error(r.empty()?"DecodeFailed":r);}
    };
    IoCounters a=readIo(); double s=now(); std::string text; int gen=0; std::string finish="length";
    double prefill=-1, firstTok=-1; IoCounters afterPrefill{};
    try{
        livePromptTotal=(int)ids.size();liveMax=maxTokens;liveReadStart=now();liveRead=0;
        for(size_t j=0;j<ids.size();j+=batch){decode(ids.data()+j,(int)std::min<size_t>(batch,ids.size()-j));liveRead=(int)std::min<size_t>(j+batch,ids.size());}
        liveRead=-1;liveWriteStart=now();liveTokens=0;
        prefill=now()-s; afterPrefill=readIo();
        logEvent(@"prefill",@{@"tokens":@(ids.size()),@"seconds":@(prefill),@"diskRead":@(afterPrefill.diskRead-a.diskRead),@"pageins":@(afterPrefill.pageins-a.pageins),@"pin":pin.row(),@"thermal":@(heatClass())});
        s=now();
        for(;gen<maxTokens;gen++){
            const float *lg=llama_get_logits_ith(ctx.get(),-1);
            llama_token id=(llama_token)(std::max_element(lg,lg+llama_vocab_n_tokens(v))-lg);
            if(llama_vocab_is_eog(v,id)||id==200010){finish="eos";break;}
            char buf[256];int l=llama_token_to_piece(v,id,buf,sizeof buf,0,false);if(l>0)text.append(buf,l);
            liveTokens=gen+1;
            if(gen==0){firstTok=now()-s;}
            update(ns(text)?:@"");
            decode(&id,1);
        }
    }catch(const std::exception &e){finish=e.what();}
    double dec=now()-s; IoCounters z=readIo();
    logEvent(@"result",@{@"finish":ns(finish),@"promptTokens":@(ids.size()),@"prefillSeconds":@(prefill),@"generated":@(gen),@"decodeSeconds":@(dec),
        @"decodeTps":@(gen>0?gen/dec:0),@"decodeDiskRead":@(prefill>=0?z.diskRead-afterPrefill.diskRead:0),@"decodePageins":@(prefill>=0?z.pageins-afterPrefill.pageins:0),
        @"majorFaults":@(z.majorFaults-a.majorFaults),@"text":ns(text)?:@"",@"pin":pin.row(),@"peakBytes":@(guard.peak.load()),@"footprint":@(footprint()),
        @"available":@(os_proc_available_memory()),@"thermal":guard.thermal.row()});
    llama_set_abort_callback(ctx.get(),nullptr,nullptr);
    logEvent(@"end",@{@"status":finish=="length"||finish=="eos"?@"finished":@"stopped",@"reason":ns(finish)});
}
