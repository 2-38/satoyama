// Satoyama private worker. No server, plugins, user prompts, tools or model writes.
// Parent retains the pipes. EOF from a closed/crashed app also ends this process.
#include <llama.h>
#include <algorithm>
#include <iostream>
#include <string>
#include <vector>
#include <cstdlib>
#include <cstdio>
#include <unistd.h>
#include <signal.h>
#include <thread>

// Only text tokens are fed to the model (one explicit position per token).
// When the shared prefix changes, the first new position is its retained
// length. Consumers need logits only at the end of the prompt or after a
// sampled token. The per-context batch is reused for the next request.
static bool decode(llama_context *ctx, llama_batch_ext *batch, const llama_token *tokens,
                   int count, int position, bool sample = true) {
    while (count > 0) {
        llama_batch_ext_clear(batch);
        const int n = std::min(count, 32);
        for (int i = 0; i < n; ++i) {
            const int32_t idx = llama_batch_ext_add_token(batch, 0, tokens[i]);
            const llama_pos at = position + i;
            if (idx < 0 || !llama_batch_ext_set_pos(batch, idx, &at) ||
                !llama_batch_ext_set_output_logits(batch, idx, sample && i == count - 1)) {
                return false;
            }
        }
        if (llama_process(ctx, LLAMA_PROCESS_TYPE_DECODE, batch) != 0) return false;
        tokens += n;
        position += n;
        count -= n;
    }
    return true;
}

int main(int argc,char **argv) {
    if(argc!=2 || getppid()==1)return 1;
    const auto parent=getppid();
    std::thread([parent]{for(;;){sleep(2);if(parent!=getppid())_exit(0);}}).detach();
    llama_backend_init();
    auto mp=llama_model_default_params();
    mp.n_gpu_layers=1000;
    auto *model=llama_model_load_from_file(argv[1],mp);
    if(!model)return 2;
    auto cp=llama_context_default_params();
    cp.n_ctx=2048;cp.n_batch=cp.n_ubatch=32;cp.n_threads=cp.n_threads_batch=4;
    auto *ctx=llama_init_from_model(model,cp);
    if(!ctx)return 3;
    auto *batch=llama_batch_ext_init(ctx);
    if(!batch)return 3;
    auto *vocab=llama_model_get_vocab(model);
    std::cout<<"ready"<<std::endl;
    std::vector<llama_token> cache;
    std::string header;
    while(std::getline(std::cin,header)) {
        unsigned mask=0, length=0;
        if(sscanf(header.c_str(),"%u %u",&mask,&length)!=2 || length==0 || length>16384 || mask>9)return 4;
        std::string prompt(length,0);
        if(!std::cin.read(prompt.data(),length))break;
        std::vector<llama_token> tokens(2048);
        int n=llama_tokenize(vocab,prompt.data(),length,tokens.data(),tokens.size(),true,true);
        if(n<=0 || n>1936){std::cout<<"{}"<<std::endl;continue;}
        tokens.resize(n);
        int shared=0;
        while(shared<n-1 && shared<(int)cache.size() && cache[shared]==tokens[shared])++shared;
        auto mem=llama_get_memory(ctx);
        if(!shared || !llama_memory_seq_rm(mem,0,shared,-1)){
            shared=0;llama_memory_clear(mem,true);
        }
        if(!decode(ctx,batch,tokens.data()+shared,n-shared,shared,mask!=9))return 5;
        cache=tokens;
        // Prefill the shared instructions without generating a decision or
        // sampling tokens. Wait for the Metal work before reporting readiness.
        if(mask==9){
            llama_synchronize(ctx);
            std::cout<<R"({"primed":true})"<<std::endl;
            continue;
        }
        std::string grammar;
        if(mask==0)grammar=R"(root ::= "{\"line\":\"" [ぁ-んァ-ン一-龯ー々、。！？…0-9]{1,46} "\"}")";
        else if(mask==8)grammar=R"(root ::= "{\"choice\":" ("true" | "false") "}")";
        else {
            grammar=R"(root ::= "{\"choice\":" ("0")";
            for(int i=0;i<3;++i)if(mask&(1<<i))grammar+=" | \""+std::to_string(16+i)+"\"";
            grammar+=") \"}\"";
        }
        auto *syntax=llama_sampler_init_grammar(vocab,grammar.c_str(),"root");
        if(!syntax)return 6;
        auto *sampler=llama_sampler_chain_init(llama_sampler_chain_default_params());
        llama_sampler_chain_add(sampler,syntax);
        llama_sampler_chain_add(sampler,llama_sampler_init_top_k(40));
        llama_sampler_chain_add(sampler,llama_sampler_init_top_p(.9f,1));
        llama_sampler_chain_add(sampler,llama_sampler_init_temp(mask ? .25f:.67f));
        llama_sampler_chain_add(sampler,llama_sampler_init_dist(LLAMA_DEFAULT_SEED));
        std::string out;
        for(int j=0;j<110;++j){
            auto token=llama_sampler_sample(sampler,ctx,-1);
            if(llama_vocab_is_eog(vocab,token))break;
            char part[512];
            int bytes=llama_token_to_piece(vocab,token,part,sizeof(part),0,false);
            if(bytes<0 || out.size()+bytes>2048)return 7;
            out.append(part,bytes);
            if(!out.empty() && out.back()=='}' && (mask || (out.size()>=2 && out[out.size()-2]=='"')))break;
            if(!decode(ctx,batch,&token,1,n+j))return 8;
        }
        llama_sampler_free(sampler);
        std::cout<<(out.empty() ? "{}":out)<<std::endl;
    }
    llama_batch_ext_free(batch);
    llama_free(ctx);
    llama_model_free(model);
    llama_backend_free();
}
