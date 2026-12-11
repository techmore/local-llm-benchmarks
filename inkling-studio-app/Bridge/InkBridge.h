// Objective-C face of the native engines, used from Swift.
// One InkRunner owns one loaded model: smol-metal (Metal, experts streamed from storage into a cache)
// or llama.cpp (CPU, memory-mapped). Both share llama.cpp's tokenizer and the same Inkling chat-channel parser.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, InkBackend) {
    InkBackendSmol = 0,
    InkBackendLlama = 1,
};

typedef NS_ENUM(NSInteger, InkChannel) {
    InkChannelAnswer = 0,
    InkChannelThinking = 1,
};

@interface InkConfig : NSObject
@property (nonatomic, copy) NSString *modelPath;
@property (nonatomic, copy) NSString *shaderDir;
@property (nonatomic) InkBackend backend;
@property (nonatomic) NSInteger contextSize;   // tokens
@property (nonatomic) NSInteger cacheMiB;      // smol-metal expert cache
@property (nonatomic) NSInteger ioThreads;     // smol-metal storage readers
@property (nonatomic) NSInteger ubatch;        // smol-metal prompt batch
@property (nonatomic) BOOL mlock;              // smol-metal: lock the expert cache (slow on the phone with 2 GB)
@property (nonatomic) NSInteger threads;       // llama.cpp CPU threads
@property (nonatomic) NSInteger batch;         // llama.cpp prompt batch
@property (nonatomic) NSInteger chatFormat;   // 0: Inkling tags, 1: ChatML with <think>
@end

@interface InkTurnResult : NSObject
@property (nonatomic) NSInteger promptTokens;      // tokens read this turn
@property (nonatomic) NSInteger reusedTokens;      // tokens kept from the previous turn
@property (nonatomic) double prefillSeconds;
@property (nonatomic) NSInteger generatedTokens;
@property (nonatomic) NSInteger thinkingTokens;
@property (nonatomic) NSInteger answerTokens;
@property (nonatomic) double decodeSeconds;
@property (nonatomic) double firstAnswerSeconds;   // from submit; -1 when no answer text
@property (nonatomic) BOOL thinkingCut;            // the thinking budget closed thinking
@property (nonatomic, copy) NSString *finishReason; // stop, length, cancelled, loop, eos, error text
@property (nonatomic, copy) NSString *answer;
@property (nonatomic, copy) NSString *thinking;
@property (nonatomic) uint64_t cacheHits;
@property (nonatomic) uint64_t cacheMisses;
@property (nonatomic) uint64_t bytesRead;
@property (nonatomic) uint64_t peakFootprint;
@property (nonatomic) double engineSeconds;     // part of decodeSeconds spent inside the engine's eval
@end

typedef void (^InkPieceHandler)(NSString *piece, InkChannel channel, NSInteger generated, NSInteger thinking);
typedef void (^InkPrefillHandler)(NSInteger done, NSInteger total);

@interface InkRunner : NSObject
@property (nonatomic, readonly) double loadSeconds;
@property (nonatomic, readonly) NSString *engineName;
@property (nonatomic, readonly) NSInteger position;   // tokens currently in the context
@property (nonatomic, readonly) NSInteger contextSize;

- (nullable instancetype)initWithConfig:(InkConfig *)config error:(NSError **)error;

/// Run one turn. With append = YES the prompt continues the current context (a follow-up message);
/// otherwise the context is cleared first. Blocks the calling thread; callbacks arrive on it.
- (InkTurnResult *)runPrompt:(NSString *)prompt
                      append:(BOOL)append
                   maxTokens:(NSInteger)maxTokens
                 thinkBudget:(NSInteger)thinkBudget
                 temperature:(double)temperature
                        seed:(uint64_t)seed
                     onPiece:(nullable InkPieceHandler)onPiece
                   onPrefill:(nullable InkPrefillHandler)onPrefill;
- (void)cancel;   // thread-safe; stops at the next token
- (void)reset;

+ (uint64_t)footprintBytes;
+ (uint64_t)availableBytes;
@end

NS_ASSUME_NONNULL_END
