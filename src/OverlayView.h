#import <UIKit/UIKit.h>
#import <MetalKit/MetalKit.h>

@interface OverlayView : MTKView <MTKViewDelegate>
+ (void)attachToWindow:(UIWindow *)window;
@end
