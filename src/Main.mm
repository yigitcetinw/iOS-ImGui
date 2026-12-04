#import "OverlayView.h"

static UIWindow *FindKeyWindow(void) {
    UIWindow *fallback = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.isKeyWindow) return window;
            if (!window.isHidden && !fallback) fallback = window;
        }
    }
    return fallback;
}

// Uygulamanin penceresi hazir olana kadar bekler, sonra overlay'i ekler.
// Pencere degisirse overlay yeni pencereye tasinir.
static void KeepAttached(void) {
    UIWindow *window = FindKeyWindow();
    if (window) [OverlayView attachToWindow:window];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        KeepAttached();
    });
}

__attribute__((constructor))
static void ImGuiHelperInit(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        KeepAttached();
    });
}
