// Logs Inkling's expert choices (ffn_moe_topk) for every layer visit, prefill and decode, as JSON lines.
#include "llama.h"
#include "ggml.h"
#include "ggml-backend.h"
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>
static FILE *out; static int phase=0; static int step=0; static const char *pname="";
static bool cb(ggml_tensor *t, bool ask, void *) {
    if (strncmp(t->name,"ffn_moe_topk-",13)!=0) return ask ? false : true;
    if (ask) return true;
    std::vector<int32_t> ids(ggml_nelements(t));
    ggml_backend_tensor_get(t, ids.data(), 0, ids.size()*4);
    int k=(int)t->ne[0], n=(int)t->ne[1];
    fprintf(out,"{\"p\":\"%s\",\"ph\":%d,\"step\":%d,\"layer\":%s,\"k\":%d,\"n\":%d,\"ids\":[",pname,phase,step,t->name+13,k,n);
    for(size_t i=0;i<ids.size();++i) fprintf(out,"%s%d",i?",":"",ids[i]);
    fprintf(out,"]}\n");
    return true;
}
int main(int argc,char**argv){
    // argv: model out maxTokens name prompt [name prompt]...
    out=fopen(argv[2],"w"); int maxTok=atoi(argv[3]);
    llama_backend_init();
    auto mp=llama_model_default_params(); mp.n_gpu_layers=0;
    auto *m=llama_model_load_from_file(argv[1],mp);
    const llama_vocab *v=llama_model_get_vocab(m);
    for(int a=4;a+1<argc;a+=2){
        auto cp=llama_context_default_params(); cp.n_ctx=2048; cp.n_batch=512; cp.n_ubatch=512; cp.n_threads=8; cp.n_threads_batch=8; cp.cb_eval=cb;
        auto *c=llama_init_from_model(m,cp);
        pname=argv[a];
        std::string prompt=std::string("<|message_system|><|content_text|>Thinking effort level: 0<|end_message|><|message_user|><|content_text|>")+argv[a+1]+"<|end_message|><|message_model|><|content_text|>";
        std::vector<llama_token> ids(prompt.size()+16);
        int n=llama_tokenize(v,prompt.c_str(),(int)prompt.size(),ids.data(),(int)ids.size(),false,true); ids.resize(n);
        phase=0; step=0;
        // prefill in phone-sized chunks of 32 so per-chunk expert unions match the phone
        for(int j=0;j<n;j+=32){ llama_decode(c,llama_batch_get_one(ids.data()+j,std::min(32,n-j))); step++; }
        phase=1; std::string text; int gen=0;
        for(step=0;step<maxTok;step++){
            const float *lg=llama_get_logits_ith(c,-1); int nv=llama_vocab_n_tokens(v);
            llama_token id=0; for(int i=1;i<nv;i++) if(lg[i]>lg[id]) id=i;
            if(llama_vocab_is_eog(v,id) || id==200010) break;
            char buf[256]; int l=llama_token_to_piece(v,id,buf,sizeof buf,0,false); if(l>0) text.append(buf,l);
            gen++; llama_decode(c,llama_batch_get_one(&id,1));
        }
        fprintf(stderr,"%s: prompt %d tokens, generated %d: %.80s\n",pname,n,gen,text.c_str());
        llama_free(c);
    }
    fclose(out); return 0;
}
