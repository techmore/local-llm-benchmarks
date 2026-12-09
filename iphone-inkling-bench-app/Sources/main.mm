#import <UIKit/UIKit.h>
#import "Transfer.h"
#import <os/proc.h>
#import <llama/llama.h>
#import <mach/mach.h>
#import <CommonCrypto/CommonDigest.h>
#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <memory>
#include <mutex>
#include <stdexcept>
#include <string>
#include <thread>
#include <vector>

using Tokens = std::vector<llama_token>;
using Clock = std::chrono::steady_clock;
static double now() { return std::chrono::duration<double>(Clock::now().time_since_epoch()).count(); }
static bool paceFlag(){return [NSProcessInfo.processInfo.environment[@"INKLING_PACE"] isEqualToString:@"1"];}
static int heatClass() { return (int)[NSProcessInfo processInfo].thermalState; }
static NSString *ns(const std::string &s) { return [[NSString alloc] initWithBytes:s.data() length:s.size() encoding:NSUTF8StringEncoding]; }
static double boot;
static UILabel *banner;
static std::mutex logMutex;
static NSURL *logURL;
// Live status shown on screen: stage text set from logged events, counters set by the generation loops.
static std::mutex stageMutex;
static NSString *stageText=@"Waiting to start";
static double stageStart=0;
static std::atomic<int> liveTokens{-1}, liveHidden{0};
static UILabel *statusLabel;
static void setStage(NSString *text){std::lock_guard<std::mutex> g(stageMutex);stageText=text;stageStart=0;}
static NSString *num(NSDictionary *f,NSString *k,NSString *fmt){id v=f[k];return [v isKindOfClass:NSNumber.class]?[NSString stringWithFormat:fmt,[v doubleValue]]:@"?";}
static void recordResult(NSString *task,double promptTokens,double prefillS,double genTokens,double decodeS,NSString *outcome,BOOL completed);
static std::atomic<int> liveRead{-1}, livePromptTotal{0}, liveMax{0}, liveTask{0}, liveTaskCount{0};
static std::atomic<double> liveReadStart{0}, liveWriteStart{0};
static void stageFromEvent(NSString *name, NSDictionary *f){
    NSString *t=nil;
    if([name isEqualToString:@"verifyStart"])t=@"Checking the model file";
    else if([name isEqualToString:@"verified"])t=@"Model file OK";
    else if([name isEqualToString:@"pinned"])t=[f[@"enabled"] boolValue]?[NSString stringWithFormat:@"Locked shared weights: %.2f GB",[f[@"pin"][@"densePinnedBytes"] doubleValue]/1e9]:@"Weight locking off";
    else if([name isEqualToString:@"runStart"])t=@"Starting";
    else if([name isEqualToString:@"loadStart"])t=@"Loading model";
    else if([name isEqualToString:@"loaded"])t=[NSString stringWithFormat:@"Model loaded in %@ s",num(f,@"loadSeconds",@"%.1f")];
    else if([name isEqualToString:@"submit"])t=[NSString stringWithFormat:@"%@: reading prompt (%@ tokens)",f[@"id"]?:[NSString stringWithFormat:@"Turn %@",f[@"turn"]],num(f,f[@"freshTokens"]?@"freshTokens":@"tokens",@"%.0f")];
    else if([name isEqualToString:@"prefill"])t=[NSString stringWithFormat:@"Prompt read in %@ s; writing",num(f,@"seconds",@"%.1f")];
    else if([name isEqualToString:@"answer"])t=[NSString stringWithFormat:@"%@ done: %@ tokens (%@)",f[@"id"],num(f,@"generatedTokens",@"%.0f"),f[@"finishReason"]];
    else if([name isEqualToString:@"reply"])t=[NSString stringWithFormat:@"Turn %@ answered: %@",f[@"turn"],f[@"text"]];
    else if([name isEqualToString:@"gate"]||[name isEqualToString:@"recovery"])t=@"Cooling down before the next task";
    else if([name isEqualToString:@"result"])t=[NSString stringWithFormat:@"Done: %@ tok/s writing",num(f,@"decodeTps",@"%.2f")];
    else if([name isEqualToString:@"end"])t=[f[@"status"] isEqualToString:@"finished"]?@"Finished":[NSString stringWithFormat:@"Stopped: %@",f[@"reason"]?:@"?"];
    else if([name isEqualToString:@"nativeError"])t=@"Engine error (see receipt)";
    if(t)setStage(t);
    if([name isEqualToString:@"answer"])
        recordResult([NSString stringWithFormat:@"Multi-IF %@",f[@"id"]],[f[@"freshTokens"] doubleValue],[f[@"prefillSeconds"] doubleValue],[f[@"generatedTokens"] doubleValue],[f[@"decodeSeconds"] doubleValue],
            [NSString stringWithFormat:@"%@, %@ visible",f[@"finishReason"],f[@"visibleTokens"]],[f[@"completed"] boolValue]);
    else if([name isEqualToString:@"result"])
        recordResult(@"Speed: refrigerator",[f[@"promptTokens"] doubleValue],[f[@"prefillSeconds"] doubleValue],[f[@"generated"] doubleValue],[f[@"decodeSeconds"] doubleValue],f[@"finish"]?:@"",
            [f[@"finish"] isEqualToString:@"length"]||[f[@"finish"] isEqualToString:@"eos"]);
}
// Results board: one row per finished task, coloured against the best saved result for the same task and settings.
static UITextView *resultsView;
static NSMutableAttributedString *resultsText;
static int tallyDone=0, tallyStopped=0, tallyBest=0, tallyRegress=0;
static NSURL *historyURL(){return [[[NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask] firstObject] URLByAppendingPathComponent:@"bonsai-history.json"];}
static NSString *envOr(NSString *k,NSString *d){NSString *v=NSProcessInfo.processInfo.environment[k];return v.length?v:d;}
static NSString *configKey(){
    return [NSString stringWithFormat:@"t%@ b%@ pin%@ cache%@ think%@%@%@",envOr(@"INKLING_THREADS",@"2"),envOr(@"INKLING_BATCH",@"8"),envOr(@"INKLING_PIN",@"1"),envOr(@"INKLING_CACHE_MB",@"0"),envOr(@"INKLING_THINK_BUDGET",@"0"),paceFlag()?@" paced":@"",[envOr(@"INKLING_READAHEAD",@"0") isEqualToString:@"0"]?@"":[@" ra" stringByAppendingString:envOr(@"INKLING_READAHEAD",@"0")]];
}
static void renderResults(){
    NSMutableAttributedString *all=[NSMutableAttributedString new];
    NSString *tally=[NSString stringWithFormat:@"This session: %d done · %d stopped · %d new best · %d regression\n",tallyDone,tallyStopped,tallyBest,tallyRegress];
    [all appendAttributedString:[[NSAttributedString alloc] initWithString:tally attributes:@{NSFontAttributeName:[UIFont boldSystemFontOfSize:14],NSForegroundColorAttributeName:UIColor.labelColor}]];
    if(resultsText)[all appendAttributedString:resultsText];
    resultsView.attributedText=all;
    if(all.length)[resultsView scrollRangeToVisible:NSMakeRange(all.length-1,1)];
}
static void recordResult(NSString *task,double promptTokens,double prefillS,double genTokens,double decodeS,NSString *outcome,BOOL completed){
    const double pre=prefillS>0?promptTokens/prefillS:0, dec=decodeS>0&&genTokens>0?genTokens/decodeS:0;
    NSString *key=[NSString stringWithFormat:@"%@ | %@",task,configKey()];
    NSMutableDictionary *hist=[[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfURL:historyURL()]?:[NSData data] options:NSJSONReadingMutableContainers error:nil] mutableCopy]?:[NSMutableDictionary new];
    NSDictionary *best=hist[key];
    const double bestDec=[best[@"decodeTps"] doubleValue], bestPre=[best[@"prefillTps"] doubleValue];
    UIColor *bg=UIColor.clearColor, *fg=UIColor.labelColor; NSString *tag=@"";
    if(!completed){fg=UIColor.systemOrangeColor;tag=@"stopped";tallyStopped++;}
    else{
        tallyDone++;
        if(!best){tag=@"first result: baseline";fg=UIColor.systemGreenColor;}
        else if(dec>bestDec*1.03){tag=@"NEW BEST";bg=[UIColor.systemYellowColor colorWithAlphaComponent:0.35];fg=UIColor.labelColor;tallyBest++;}
        else if(dec>=bestDec*0.97){tag=@"matches best";fg=UIColor.systemGreenColor;}
        else if(dec<bestDec*0.90){tag=@"regression";fg=UIColor.systemRedColor;tallyRegress++;}
        else{tag=@"slightly below best";fg=UIColor.secondaryLabelColor;}
        if(!best||dec>bestDec){hist[key]=@{@"decodeTps":@(dec),@"prefillTps":@(MAX(pre,bestPre)),@"at":[NSDate.date description]};
            [[NSJSONSerialization dataWithJSONObject:hist options:NSJSONWritingPrettyPrinted error:nil] writeToURL:historyURL() atomically:YES];}
    }
    NSString *vs=best?[NSString stringWithFormat:@" (best %.2f)",bestDec]:@"";
    NSString *row=[NSString stringWithFormat:@"\n%@  %@\n  read %.0f tok in %.1f s = %.2f tok/s · write %.0f tok in %.1f s = %.2f tok/s%@ · %@\n",
        task,tag,promptTokens,prefillS,pre,genTokens,decodeS,dec,vs,outcome];
    dispatch_async(dispatch_get_main_queue(),^{
        if(!resultsText)resultsText=[NSMutableAttributedString new];
        [resultsText appendAttributedString:[[NSAttributedString alloc] initWithString:row attributes:@{NSFontAttributeName:[UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular],NSForegroundColorAttributeName:fg,NSBackgroundColorAttributeName:bg}]];
        renderResults();
    });
}
static bool livePausedFlag();
static NSString *statusLine(){
    std::lock_guard<std::mutex> g(stageMutex);
    if(stageStart==0)stageStart=now();
    static NSArray *heat=@[@"cool",@"fair",@"serious",@"critical"];
    int h=heatClass();
    NSMutableString *s=[NSMutableString stringWithFormat:@"%@\n%.0f s · %@ · %.1f GB free",stageText,now()-stageStart,h<4?heat[h]:@"?",os_proc_available_memory()/1e9];
    if(liveTaskCount>0)[s appendFormat:@" · task %d/%d",liveTask.load(),liveTaskCount.load()];
    if(livePausedFlag())[s appendString:@"\nPAUSED: cooling (serious heat)"];
    else if(paceFlag()&&h==1)[s appendString:@" · paced (fair heat)"];
    const int read=liveRead.load(), total=livePromptTotal.load(), tok=liveTokens.load(), cap=liveMax.load();
    if(read>=0 && read<total){
        const double el=now()-liveReadStart.load();
        if(read>0)[s appendFormat:@"\nreading %d/%d · %.2f tok/s · ~%.0f s left",read,total,read/el,(total-read)/(read/el)];
        else [s appendFormat:@"\nreading 0/%d",total];
    } else if(tok>=0){
        const double el=now()-liveWriteStart.load(), rate=tok>0&&el>0?tok/el:0;
        [s appendFormat:@"\nwriting %d tokens (%d thinking) · %.2f tok/s",tok,liveHidden.load(),rate];
        if(rate>0&&cap>tok)[s appendFormat:@" · at most ~%.0f s left",(cap-tok)/rate];
    }
    return s;
}
static void logEvent(NSString *name, NSDictionary *fields) {
    std::lock_guard<std::mutex> guard(logMutex);
    NSMutableDictionary *m = [fields mutableCopy];
    m[@"event"]=name; m[@"sinceLaunch"]=@(now()-boot); m[@"pid"]=@([[NSProcessInfo processInfo] processIdentifier]);
    NSData *data=[NSJSONSerialization dataWithJSONObject:m options:0 error:nil];
    FILE *f=fopen(logURL.fileSystemRepresentation,"ab");
    if (!f || !data) throw std::runtime_error("receipt unavailable");
    fwrite(data.bytes,1,data.length,f); fputc('\n',f); fflush(f); fsync(fileno(f)); fclose(f);
    stageFromEvent(name,fields);
}
static void update(NSString *s) { dispatch_async(dispatch_get_main_queue(),^{banner.text=s;}); }
struct Thermal {
    std::mutex mutex; std::atomic<bool> running{true}; std::thread ticker;
    double previous=now(), lower=0,upper=0,gap=0; int previousClass=heatClass(),maximum=previousClass;
    Thermal() : ticker() { ticker=std::thread([this]{ while(running){std::this_thread::sleep_for(std::chrono::milliseconds(250)); sample();} }); }
    ~Thermal(){running=false; ticker.join();}
    void sample(){std::lock_guard<std::mutex> lock(mutex);const double t=now(),d=t-previous;int h=heatClass();
        if(d>2)upper+=d;else{if(h>=2&&previousClass>=2)lower+=d;if(h>=2||previousClass>=2)upper+=d;}
        gap=std::max(gap,d);maximum=std::max(maximum,h);previous=t;previousClass=h;}
    bool stop(){sample();std::lock_guard<std::mutex> lock(mutex);return lower>30;}
    NSDictionary *row(){sample();std::lock_guard<std::mutex> lock(mutex);return @{@"hotSecondsLower":@(lower),@"hotSecondsUpper":@(upper),@"maximumThermal":@(maximum),@"endingThermal":@(previousClass),@"maxSampleGapSeconds":@(gap)};}
};
static uint64_t footprint(){task_vm_info_data_t t={};mach_msg_type_number_t c=TASK_VM_INFO_COUNT;
    return task_info(mach_task_self(),TASK_VM_INFO,(task_info_t)&t,&c)==KERN_SUCCESS?t.phys_footprint:0;}
static double secondsLimit = 300;
static double started;
static std::atomic<uint64_t> peakBytes{0};
static std::atomic<bool> stopped{false};

static int envInt(NSString *k,int d){NSString *v=NSProcessInfo.processInfo.environment[k];return v.length?v.intValue:d;}
static int benchThreads(){return envInt(@"INKLING_THREADS",2);}
static int benchBatch(){return envInt(@"INKLING_BATCH",8);}
static bool answerPrefill(){return [NSProcessInfo.processInfo.environment[@"INKLING_ANSWER_PREFILL"] isEqualToString:@"1"];}
static bool abortProbe(void*) {
    return stopped || now() - started > secondsLimit || os_proc_available_memory() < 192ULL * 1024 * 1024;
}

static void verifyFile(NSURL *file) {
    logEvent(@"verifyStart",@{});
    FILE *raw = fopen(file.fileSystemRepresentation,"rb");
    if (!raw) throw std::runtime_error("GGUF missing");
    std::unique_ptr<FILE,decltype(&fclose)> f(raw,fclose);
    CC_SHA256_CTX sha;
    CC_SHA256_Init(&sha);
    std::vector<char> buf(1024*1024);
    size_t size, total=0;
    while ((size=fread(buf.data(),1,buf.size(),f.get()))) {
        CC_SHA256_Update(&sha,buf.data(),(CC_LONG)size);
        total+=size;
    }
    unsigned char sum[32];
    CC_SHA256_Final(sum,&sha);
    char hex[65]={};
    for (int i=0;i<32;++i) snprintf(hex+i*2,3,"%02x",sum[i]);
    if (total!=7664593536LL || strcmp(hex,"7f6716b2c1afcd00cedf3ca49e2ac61c19074c7eea01f81ab2e4498968d40529"))
        throw std::runtime_error("GGUF size or digest mismatch");
    logEvent(@"verified",@{@"bytes":@(total)});
}

static void probe(NSURL *file) {
    const bool retry=[NSProcessInfo.processInfo.environment[@"INKLING_COOL_RETRY"] isEqualToString:@"1"];
    const double preflightLimit=retry?1200:300;
    double nextSample=0;
    double nominalSince=now(), preflight=now();
    while (now()-nominalSince < 5) {
        if(now()>=nextSample) {
            logEvent(@"preflightSample",@{@"thermal":@(heatClass()),@"waitSeconds":@(now()-preflight),@"power":@(UIDevice.currentDevice.batteryState)});
            nextSample=now()+15;
        }
        if (heatClass()!=0) nominalSince=now();
        if (now()-preflight>preflightLimit) throw std::runtime_error("preflight timeout");
        std::this_thread::sleep_for(std::chrono::milliseconds(250));
    }
    Thermal gate;
    started=now();
    std::atomic<bool> reading{true};
    std::thread monitor([&]{
        size_t count=0;
        while(reading) {
            uint64_t bytes=footprint();peakBytes=std::max(peakBytes.load(),bytes);
            if(gate.stop()) stopped=true;
            if(count++ % 20 == 0) logEvent(@"sample",@{@"thermal":@(heatClass()),@"footprint":@(bytes),@"available":@(os_proc_available_memory())});
            std::this_thread::sleep_for(std::chrono::milliseconds(250));
        }
    });
    struct Stop { std::atomic<bool>& running; std::thread& thread; ~Stop(){running=false;thread.join();} } stop{reading,monitor};
    llama_log_set([](ggml_log_level level,const char *text,void*){
        if(level==GGML_LOG_LEVEL_ERROR && text) {
            NSString *line=[NSString stringWithUTF8String:text];
            if(line) logEvent(@"nativeError",@{@"detail":line});
        }
    },nullptr);
    llama_model_params mp=llama_model_default_params();
    mp.n_gpu_layers=0;mp.load_mode=LLAMA_LOAD_MODE_MMAP;mp.lazy_mode=LLAMA_LAZY_MODE_ON;mp.use_extra_bufts=false;
    mp.progress_callback=[](float,void*){return !abortProbe(nullptr);};
    logEvent(@"loadStart",@{@"thermal":@(heatClass()),@"battery":@(UIDevice.currentDevice.batteryLevel),@"power":@(UIDevice.currentDevice.batteryState)});
    std::unique_ptr<llama_model,decltype(&llama_model_free)> model(llama_model_load_from_file(file.fileSystemRepresentation,mp),llama_model_free);
    if(!model) throw std::runtime_error("model open failed or aborted");
    auto cp=llama_context_default_params();
    cp.n_ctx=128;cp.n_batch=benchBatch();cp.n_ubatch=benchBatch();cp.n_threads=benchThreads();cp.n_threads_batch=benchThreads();cp.op_offload=false;cp.offload_kqv=false;cp.abort_callback=abortProbe;
    std::unique_ptr<llama_context,decltype(&llama_free)> ctx(llama_init_from_model(model.get(),cp),llama_free);
    if(!ctx) throw std::runtime_error("context open failed");
    logEvent(@"loaded",@{@"loadSeconds":@(now()-started),@"footprint":@(footprint())});
    const llama_vocab *v=llama_model_get_vocab(model.get());
    const char *questions[]={"Reply with only the digit 7.","What is 2 plus 2? Reply with only the digit."};
    NSString *expected[] = {@"7", @"4"};
    for (int turn=0;turn<2;turn++) {
        if(turn) llama_memory_clear(llama_get_memory(ctx.get()),true);
        const std::string prompt=std::string("<|message_system|><|content_text|>Thinking effort level: 0<|end_message|><|message_user|><|content_text|>")+questions[turn]+"<|end_message|><|message_model|><|content_text|>";
        Tokens ids(prompt.size()+8);
        int n=llama_tokenize(v,prompt.c_str(),(int)prompt.size(),ids.data(),(int)ids.size(),false,true);
        if(n<=0 || n>96) throw std::runtime_error("bad prompt tokens");
        double submit=now();logEvent(@"submit",@{@"turn":@(turn+1),@"tokens":@(n)});
        auto decode=[&](llama_token *p,int len){
            if(abortProbe(nullptr)||llama_decode(ctx.get(),llama_batch_get_one(p,len))) throw std::runtime_error("decode failed or bounded stop");
        };
        for(int i=0;i<n;i+=8) decode(ids.data()+i,std::min(8,n-i));
        double prefill=now()-submit;std::string answer;
        int count=0;double first=-1,visible=-1;bool eos=false;
        while(count<8){
            const float *logits=llama_get_logits_ith(ctx.get(),-1);
            if(!logits) throw std::runtime_error("no token logits");
            llama_token token=(llama_token)(std::max_element(logits, logits+llama_vocab_n_tokens(v))-logits);
            char buf[256];
            int len=llama_token_to_piece(v,token,buf,sizeof(buf),0,true);
            if(len<0) throw std::runtime_error("invalid token piece");
            std::string piece(buf,len);
            if(llama_vocab_is_eog(v,token)||piece=="<|end_message|>"||piece=="<|content_model_end_sampling|>"){eos=true;break;}
            if(piece.find("<|")!=std::string::npos) break;
            answer+=piece;count++;
            NSString *text=ns(answer);
            if(text && [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length) {
                if(first<0) {
                    first=now()-submit;
                    dispatch_sync(dispatch_get_main_queue(),^{banner.text=text;[banner layoutIfNeeded];});
                    visible=now()-submit;
                    logEvent(@"firstVisible",@{@"turn":@(turn+1),@"submitToLabelSeconds":@(visible),@"submitToNativeSeconds":@(first),@"launchToLabelSeconds":@(now()-boot)});
                } else update(text);
            }
            if(count<8) decode(&token,1);
        }
        NSString *reply=ns(answer)?:@"";
        logEvent(@"reply",@{@"turn":@(turn+1),@"text":reply,@"exact":[reply isEqualToString:expected[turn]]?@YES:@NO,@"tokens":@(count),@"eos":@(eos),@"prefillSeconds":@(prefill),@"turnSeconds":@(now()-submit),@"peakBytes":@(peakBytes.load())});
        const double recovered=now();
        while(now()-recovered<30 && !gate.stop()) std::this_thread::sleep_for(std::chrono::milliseconds(250));
        NSDictionary *observed=gate.row();
        logEvent(@"recovery",@{@"turn":@(turn+1),@"thermal":observed});
        if(turn==0 && (![reply isEqualToString:expected[0]] || !eos ||
           [observed[@"maximumThermal"] intValue]>1 || [observed[@"maxSampleGapSeconds"] doubleValue]>2 ||
           heatClass()>1 || abortProbe(nullptr))) break;
    }
    logEvent(@"end",@{@"thermal":gate.row(),@"peakBytes":@(peakBytes.load()),@"status":@"finished"});
}
#include "Pin.h"
#include "MultiIF.inc"
#include "Speed.inc"
#include "Smol.inc"
static bool livePausedFlag(){return livePaused.load();}
@interface Scene: UIResponder<UIWindowSceneDelegate>
@property(nonatomic,strong) UIWindow *window;
@end
@implementation Scene
-(void)scene:(UIScene*)scene willConnectToSession:(UISceneSession*)session options:(UISceneConnectionOptions*)options {
    UIApplication *app=UIApplication.sharedApplication;
    boot=now();self.window=[[UIWindow alloc]initWithWindowScene:(UIWindowScene*)scene];UIViewController *vc=[UIViewController new];
    UIView *root=[UIView new];root.backgroundColor=UIColor.systemBackgroundColor;vc.view=root;
    UILabel *status=[UILabel new];status.numberOfLines=0;status.font=[UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightRegular];status.textColor=UIColor.secondaryLabelColor;status.text=@"Waiting to start";statusLabel=status;
    UILabel *label=[UILabel new];label.textAlignment=NSTextAlignmentCenter;label.numberOfLines=0;label.text=@"Inkling benchmark";banner=label;
    UITextView *results=[UITextView new];results.editable=NO;results.backgroundColor=UIColor.secondarySystemBackgroundColor;results.layer.cornerRadius=8;resultsView=results;
    for(UIView *l in @[status,label,results]){l.translatesAutoresizingMaskIntoConstraints=NO;[root addSubview:l];}
    UILayoutGuide *safe=root.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [status.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8],[status.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],[status.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [label.topAnchor constraintEqualToAnchor:status.bottomAnchor constant:16],[label.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],[label.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],[label.bottomAnchor constraintLessThanOrEqualToAnchor:results.topAnchor constant:-8],
        [results.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:8],[results.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-8],[results.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-8],[results.heightAnchor constraintEqualToAnchor:root.heightAnchor multiplier:0.45]]];
    renderResults();
    self.window.rootViewController=vc;[self.window makeKeyAndVisible];
    [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer*){statusLabel.text=statusLine();}];
    if(![NSProcessInfo.processInfo.environment[@"INKLING_PROBE"] isEqualToString:@"1"])return;
    UIDevice.currentDevice.batteryMonitoringEnabled=YES;app.idleTimerDisabled=YES;
    NSURL *docs=[[NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask] firstObject];
    BOOL multi=[NSProcessInfo.processInfo.environment[@"INKLING_MULTI"] isEqualToString:@"1"];
    BOOL retry=[NSProcessInfo.processInfo.environment[@"INKLING_COOL_RETRY"] isEqualToString:@"1"];
    BOOL diagnostic=[NSProcessInfo.processInfo.environment[@"INKLING_DIAG"] isEqualToString:@"1"];
    BOOL extended=[NSProcessInfo.processInfo.environment[@"INKLING_EXTENDED"] isEqualToString:@"1"];
    BOOL speed=[NSProcessInfo.processInfo.environment[@"INKLING_SPEED"] isEqualToString:@"1"];
    logURL=[docs URLByAppendingPathComponent:speed?@"bonsai-speed.jsonl":extended?@"bonsai-extended.jsonl":diagnostic?@"bonsai-native-diag.jsonl":multi?@"bonsai-multi.jsonl":(retry?@"bonsai-cool-retry.jsonl":@"bonsai-probe-v2.jsonl")];
    NSString *tag=NSProcessInfo.processInfo.environment[@"INKLING_TAG"];if(tag.length)logURL=[docs URLByAppendingPathComponent:[NSString stringWithFormat:@"%@-%@.jsonl",logURL.URLByDeletingPathExtension.lastPathComponent,tag]];
    if([NSFileManager.defaultManager fileExistsAtPath:logURL.path]){label.text=@"This benchmark already has a receipt.";app.idleTimerDisabled=NO;return;}
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{@autoreleasepool {
        try {
            auto file=[docs URLByAppendingPathComponent:@"Inkling-2-Mini-Bonsai-QAT-v2-Mobile-IQ2_XXS.gguf"];
            if([NSProcessInfo.processInfo.environment[@"INKLING_CHUNKS"] isEqualToString:@"1"]) assembleInkling(docs,file);
            verifyFile(file);
            llama_backend_init();
            if(speed&&[NSProcessInfo.processInfo.environment[@"INKLING_SMOL"] isEqualToString:@"1"]) smolRun(file); else if(speed) speedRun(file); else if(multi) multiIF(file); else probe(file);
        }catch(const std::exception &e){logEvent(@"end",@{@"status":@"error",@"reason":[NSString stringWithUTF8String:e.what()]});update(@"Benchmark stopped");}
        dispatch_async(dispatch_get_main_queue(),^{UIApplication.sharedApplication.idleTimerDisabled=NO;});
    }});
    return;
}
@end
@interface Delegate: UIResponder<UIApplicationDelegate>
@end
@implementation Delegate
-(UISceneConfiguration *)application:(UIApplication *)application configurationForConnectingSceneSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    UISceneConfiguration *config=[[UISceneConfiguration alloc] initWithName:@"Model benchmark" sessionRole:session.role];config.delegateClass=Scene.class;return config;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(Delegate.class));}}
