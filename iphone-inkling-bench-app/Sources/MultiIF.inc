// Heat pacing (INKLING_PACE=1): nominal runs flat out; fair sleeps as long as the last engine call took
// (about a 50% duty cycle); serious pauses until the phone is back to fair.
static bool paceOn(){return [NSProcessInfo.processInfo.environment[@"INKLING_PACE"] isEqualToString:@"1"];}
static std::atomic<bool> livePaused{false};
static void pace(double lastCompute,double &paused,double &slept){
    if(!paceOn())return;
    int h=heatClass();
    if(h>=2){
        livePaused=true;const double t0=now();
        while(heatClass()>=2 && now()-t0<600)std::this_thread::sleep_for(std::chrono::milliseconds(500));
        paused+=now()-t0;livePaused=false;
    } else if(h==1 && lastCompute>0){
        const double d=std::min(lastCompute,5.0);
        std::this_thread::sleep_for(std::chrono::milliseconds((int)(d*1000)));slept+=d;
    }
}
static const char *sharedSystem = "You are running entirely on this iPhone through the TensorFold engine. You work offline and need no internet connection. The app reads your answers aloud when the user asks by voice.";
struct StageGuard {
    Thermal thermal;
    std::atomic<bool> running{true};
    std::atomic<uint64_t> peak{0};
    double start = now();
    std::thread monitor;
    StageGuard() : monitor([this]{
        while(running) {
            peak=std::max(peak.load(),footprint());
            std::this_thread::sleep_for(std::chrono::milliseconds(250));
        }
    }) {}
    ~StageGuard(){running=false;monitor.join();}
    std::string reason(){
        if(paceOn()){
            if(heatClass()>=3) return "ThermalCritical";
            if(thermal.row()&&[thermal.row()[@"hotSecondsLower"] doubleValue]>900) return "ThermalRework";
        } else if(thermal.stop()) return "ThermalRework";
        if(os_proc_available_memory()<192ULL*1024*1024) return "MemoryReserve";
        if(now()-start>(paceOn()?2400:600)) return "StageTimeBudget";
        return {};
    }
    static bool abort(void *ctx){return !static_cast<StageGuard*>(ctx)->reason().empty();}
};
static Tokens inkTokens(const llama_vocab *v,const std::string &s) {
    Tokens ids(s.size()+8);
    int n=llama_tokenize(v,s.c_str(),(int)s.size(),ids.data(),(int)ids.size(),false,true);
    if(n<=0)throw std::runtime_error("tokenization failed");
    ids.resize(n);return ids;
}
static void multiIF(NSURL *file) {
    double start=now();
    if(heatClass()!=0) setStage(@"Waiting for the phone to be cool");
    while(heatClass()!=0 && now()-start<600)std::this_thread::sleep_for(std::chrono::milliseconds(250));
    if(heatClass()!=0)throw std::runtime_error("NominalPreflightTimeout");
    NSURL *fixture=[NSBundle.mainBundle URLForResource:@"multi" withExtension:@"json"];
    NSArray *tasks=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfURL:fixture] options:0 error:nil];
    if(tasks.count!=9)throw std::runtime_error("invalid suite");
    logEvent(@"runStart",@{@"channelMode":@"native",@"reasoningEffort":@"none",@"context":@2048,@"maxTokens":@(envInt(@"INKLING_MAX_TOKENS",256)),@"thinkBudget":@(envInt(@"INKLING_THINK_BUDGET",0)),@"threads":@(benchThreads()),@"batch":@(benchBatch()),@"answerPrefill":@(answerPrefill()),@"thermal":@(heatClass()),@"battery":@(UIDevice.currentDevice.batteryLevel),@"power":@(UIDevice.currentDevice.batteryState)});
    WeightPin pin;
    const bool pinOn=![NSProcessInfo.processInfo.environment[@"INKLING_PIN"] isEqualToString:@"0"];
    double pinStart=now();
    if(pinOn){ if(pin.open(file.fileSystemRepresentation,[NSBundle.mainBundle URLForResource:@"bonsai-layout" withExtension:@"json"])) pin.pinDense(); }
    logEvent(@"pinned",@{@"enabled":@(pinOn),@"seconds":@(now()-pinStart),@"pin":pin.row(),@"available":@(os_proc_available_memory())});
    const int thinkBudget=envInt(@"INKLING_THINK_BUDGET",0), maxTokens=envInt(@"INKLING_MAX_TOKENS",256);
    double openStart=now();
    auto mp=llama_model_default_params();
    mp.n_gpu_layers=0;mp.load_mode=LLAMA_LOAD_MODE_MMAP;mp.lazy_mode=LLAMA_LAZY_MODE_ON;mp.use_extra_bufts=false;
    std::unique_ptr<llama_model,decltype(&llama_model_free)> model(llama_model_load_from_file(file.fileSystemRepresentation,mp),llama_model_free);
    if(!model)throw std::runtime_error("ModelOpenFailed");
    auto cp=llama_context_default_params();cp.n_ctx=2048;cp.n_batch=benchBatch();cp.n_ubatch=benchBatch();cp.n_threads=benchThreads();cp.n_threads_batch=benchThreads();cp.offload_kqv=false;cp.op_offload=false;
    std::unique_ptr<llama_context,decltype(&llama_free)> ctx(llama_init_from_model(model.get(),cp),llama_free);
    if(!ctx)throw std::runtime_error("ContextOpenFailed");
    const llama_vocab *v=llama_model_get_vocab(model.get());
    logEvent(@"loaded",@{@"loadSeconds":@(now()-openStart),@"preflightSeconds":@(openStart-start),@"footprint":@(footprint())});
    std::string dialog;Tokens cached;
    liveTaskCount=(int)tasks.count;
    for(NSUInteger i=0;i<tasks.count;++i) {
        liveTask=(int)i+1;liveTokens=-1;liveHidden=0;
        NSDictionary *task=tasks[i];NSString *key=task[@"id"];
        const bool reset=i==0 || [task[@"resetBefore"] boolValue];
        if(reset) {
            dialog=std::string("<|message_system|><|content_text|>")+sharedSystem+"<|end_message|><|message_system|><|content_text|>Thinking effort level: 0<|end_message|>";
            llama_memory_clear(llama_get_memory(ctx.get()),true);cached.clear();
        }
        std::string turnBase=dialog+"<|message_user|><|content_text|>"+[task[@"prompt"] UTF8String]+"<|end_message|>";
        std::string prompt=turnBase+(answerPrefill()?"<|message_model|><|content_text|>":"");
        Tokens ids=inkTokens(v,prompt);
        if(ids.size()+maxTokens>2048)throw std::runtime_error("ContextFull");
        StageGuard guard;
        llama_set_abort_callback(ctx.get(),StageGuard::abort,&guard);
        double submitted=now();
        // The visible-only history may diverge from generated hidden reasoning. Reuse just verified prefix positions.
        size_t reuse=0;
        while(reuse<cached.size() && reuse<ids.size() && cached[reuse]==ids[reuse]) ++reuse;
        if(reuse!=cached.size()){
            // Inkling's recurrent state does not provide arbitrary suffix rewind.
            llama_memory_clear(llama_get_memory(ctx.get()),true);reuse=0;
        }
        logEvent(@"submit",@{@"id":key,@"resetBefore":@(reset),@"freshTokens":@(ids.size()-reuse),@"cachedTokens":@(reuse),@"thermal":@(heatClass())});
        double paused=0,paceSleep=0,lastCompute=0;
        auto decode=[&](llama_token *ptr,int n){
            pace(lastCompute,paused,paceSleep);
            const double callStart=now();
            struct Timer{double &out;double t0;~Timer(){out=now()-t0;}} timer{lastCompute,callStart};
            auto reason=guard.reason();
            if(!reason.empty())throw std::runtime_error(reason);
            if(llama_decode(ctx.get(),llama_batch_get_one(ptr,n))!=0){
                reason=guard.reason();throw std::runtime_error(reason.empty()?"DecodeFailed":reason);
            }
        };
        int generated=0,hidden=0,visibleTokens=0;bool forcedClose=false;double first=-1,prefill=-1;bool completed=false;
        std::string visible,finish="length";enum class Channel{none,hidden,text};Channel channel=answerPrefill()?Channel::text:Channel::none;
        try {
            livePromptTotal=(int)(ids.size()-reuse);liveMax=maxTokens;liveReadStart=now();liveRead=0;
            for(size_t j=reuse;j<ids.size();j+=benchBatch()){decode(ids.data()+j,(int)std::min<size_t>(benchBatch(),ids.size()-j));liveRead=(int)std::min<size_t>(j+benchBatch()-reuse,ids.size()-reuse);}
            liveRead=-1;liveWriteStart=now();liveTokens=0;
            prefill=now()-submitted;cached=ids;
            for(int k=0;k<maxTokens;k++){
                const float *logits=llama_get_logits_ith(ctx.get(),-1);
                if(!logits)throw std::runtime_error("NoLogits");
                llama_token id=(llama_token)(std::max_element(logits,logits+llama_vocab_n_tokens(v))-logits);
                char raw[256];int n=llama_token_to_piece(v,id,raw,sizeof(raw),0,true);
                std::string piece;
                if(n<0){
                    std::vector<char> buf(-n);n=llama_token_to_piece(v,id,buf.data(),(int)buf.size(),0,true);
                    if(n<0)throw std::runtime_error("TokenPieceFailed");
                    piece.assign(buf.data(),n);
                }else piece.assign(raw,n);
                if(id==200006 || (llama_vocab_is_eog(v,id) && id!=200010)){finish="eos";break;}
                if(id==200008) channel=Channel::hidden;
                else if(id==200004) channel=Channel::text;
                else if(id==200010 || id==200001 || llama_vocab_is_control(v,id)) channel=Channel::none;
                else {
                    if(channel==Channel::text){
                        visible+=piece;visibleTokens++;
                        NSString *text=ns(visible);
                        if(text && [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length){
                            if(first<0){
                                dispatch_sync(dispatch_get_main_queue(),^{banner.text=text;});
                                first=now()-submitted;logEvent(@"firstVisible",@{@"id":key,@"seconds":@(first)});
                            }else update(text);
                        }
                    }else if(channel==Channel::hidden)hidden++;
                }
                generated++;liveTokens=generated;liveHidden=hidden;
                if(thinkBudget>0 && channel==Channel::hidden && hidden>=thinkBudget && !forcedClose){
                    // Budget spent: close the thinking message and open the answer, as the chat template writes them.
                    forcedClose=true;
                    Tokens close=inkTokens(v,"<|end_message|><|message_model|><|content_text|>");
                    decode(&id,1);cached.push_back(id);
                    decode(close.data(),(int)close.size());cached.insert(cached.end(),close.begin(),close.end());
                    channel=Channel::text;continue;
                }
                if(k!=maxTokens-1){decode(&id,1);cached.push_back(id);}
            }
            completed=true;
        } catch(const std::exception &e){finish=e.what();}
        double elapsed=now()-submitted;
        NSString *reply=ns(visible);
        if(!reply){while(!visible.empty()&&!(reply=ns(visible)))visible.pop_back();}
        if(!reply)reply=@"";
        logEvent(@"answer",@{@"id":key,@"reply":reply,@"completed":@(completed),@"hasVisibleAnswer":@(first>=0),@"visibleTokens":@(visibleTokens),@"hiddenTokens":@(hidden),@"thinkingForcedClosed":@(forcedClose),@"pausedSeconds":@(paused),@"paceSleepSeconds":@(paceSleep),@"generatedTokens":@(generated),@"finishReason":ns(finish),@"freshTokens":@(ids.size()-reuse),@"prefillSeconds":@(prefill),@"turnSeconds":@(elapsed),@"decodeSeconds":@(prefill>=0?elapsed-prefill:0),@"firstVisibleSeconds":first<0?(id)NSNull.null:@(first),@"peakBytes":@(guard.peak.load()),@"thermal":@(heatClass())});
        // Reconstruct published visible conversation only. Never store or replay private reasoning as text.
        dialog=turnBase;
        dialog+="<|message_model|><|content_text|>"+visible+"<|end_message|>";
        dialog+="<|content_model_end_sampling|>";
        const double rest=now();
        while(completed && (heatClass()>=(paceOn()?1:2) || (i+1==tasks.count && now()-rest<30)) && guard.reason().empty())
            std::this_thread::sleep_for(std::chrono::milliseconds(250));
        NSDictionary *thermals=guard.thermal.row();
        logEvent(@"gate",@{@"id":key,@"thermal":thermals,@"recoverySeconds":@(now()-rest)});
        llama_set_abort_callback(ctx.get(),nullptr,nullptr);
        auto stopped=guard.reason();
        if(!completed||!stopped.empty()){logEvent(@"end",@{@"status":@"stopped",@"reason":ns(completed?stopped:finish)});return;}
    }
    logEvent(@"end",@{@"status":@"finished"});
}
