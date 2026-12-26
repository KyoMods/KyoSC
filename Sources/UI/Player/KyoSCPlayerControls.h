#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT const CGFloat kKyoSCPlayerHeaderButtonSize;

@interface KyoSCGlassScrubber : UIControl
@property (nonatomic, assign) CGFloat value; // 0..1
@property (nonatomic, assign, readonly) BOOL scrubbing;
@end

@interface KyoSCGlassCircleButton : UIControl
@property (nonatomic, strong) UIVisualEffectView *glassView;
@property (nonatomic, strong) UIImageView *glyphView;
- (instancetype)initWithSymbol:(NSString *)symbol pointSize:(CGFloat)pointSize;
@end

@interface KyoSCMorphLinkProxy : NSObject
@property (nonatomic, weak, nullable) id target;
@property (nonatomic, assign) SEL selector;
- (instancetype)initWithTarget:(id)target selector:(SEL)selector;
- (void)step:(CADisplayLink *)link;
@end

NS_ASSUME_NONNULL_END
