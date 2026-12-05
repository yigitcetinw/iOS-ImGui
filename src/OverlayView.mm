#import "OverlayView.h"
#include "imgui.h"
#include "imgui_impl_metal.h"

@implementation OverlayView {
    id<MTLCommandQueue> _queue;
    CFTimeInterval _lastTime;
    CGRect _menuRect;
    bool _menuOpen;
    
}

+ (void)attachToWindow:(UIWindow *)window {
    static OverlayView *overlay;
    if (!overlay) {
        id<MTLDevice> device = MTLCreateSystemDefaultDevice();
        if (!device) return;
        overlay = [[OverlayView alloc] initWithFrame:window.bounds device:device];
    }
    if (overlay.superview != window) {
        overlay.frame = window.bounds;
        [window addSubview:overlay];
    }
    [window bringSubviewToFront:overlay];
}

- (instancetype)initWithFrame:(CGRect)frame device:(id<MTLDevice>)device {
    if ((self = [super initWithFrame:frame device:device])) {
        _queue = [device newCommandQueue];

        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.opaque = NO;
        self.backgroundColor = UIColor.clearColor;
        self.clearColor = MTLClearColorMake(0, 0, 0, 0);
        self.layer.zPosition = 10000;
        self.preferredFramesPerSecond = 60;
        self.delegate = self;
        UIDevice.currentDevice.batteryMonitoringEnabled = YES;

        IMGUI_CHECKVERSION();
        ImGui::CreateContext();
        ImGuiIO &io = ImGui::GetIO();
        io.IniFilename = nullptr;
        
        ImGuiStyle &style = ImGui::GetStyle();
        style.WindowTitleAlign = ImVec2(0.5f, 0.5f);
        style.WindowRounding = 5.f;
        style.ChildRounding = 5.f;
		style.FrameRounding = 5.f;
		
		ImVec4* colors = style.Colors;
        colors[ImGuiCol_FrameBg] = ImVec4(0.2f, 0.2f, 0.2f, 1.f);
        colors[ImGuiCol_FrameBgHovered] = ImVec4(0.4f, 0.4f, 0.4f, 1.f);
        colors[ImGuiCol_FrameBgActive] = ImVec4(0.4f, 0.4f, 0.4f, 1.f);
        colors[ImGuiCol_TitleBgActive] = ImVec4(0.2f, 0.2f, 0.2f, 1.f);
        colors[ImGuiCol_CheckMark] = ImVec4(1.f, 0.f, 0.f, 1.f);
        colors[ImGuiCol_CheckboxSelectedBg] = ImVec4(0.2f, 0.2f, 0.2f, 1.f);
        colors[ImGuiCol_SliderGrab] = ImVec4(1.f, 0.f, 0.f, 1.f);
        colors[ImGuiCol_SliderGrabActive] = ImVec4(1.f, 0.f, 0.f, 1.f);
        colors[ImGuiCol_Button] = ImVec4(0.2f, 0.2f, 0.2f, 1.f);
        colors[ImGuiCol_ButtonHovered] = ImVec4(0.4f, 0.4f, 0.4f, 1.f);
        colors[ImGuiCol_ButtonActive] = ImVec4(0.4f, 0.4f, 0.4f, 1.f);
        colors[ImGuiCol_Header] = ImVec4(0.2f, 0.2f, 0.2f, 1.f);
        colors[ImGuiCol_HeaderHovered] = ImVec4(0.4f, 0.4f, 0.4f, 1.f);
        colors[ImGuiCol_HeaderActive] = ImVec4(0.4f, 0.4f, 0.4f, 1.f);
        colors[ImGuiCol_Tab] = ImVec4(0.2f, 0.2f, 0.2f, 1.f);
        colors[ImGuiCol_TabHovered] = ImVec4(0.4f, 0.4f, 0.4f, 1.f);
        colors[ImGuiCol_TabSelected] = ImVec4(0.4f, 0.4f, 0.4f, 1.f);
        colors[ImGuiCol_TabSelectedOverline] = ImVec4(1.f, 0.f, 0.f, 1.f);
        colors[ImGuiCol_TabDimmed] = ImVec4(0.15f, 0.15f, 0.15f, 1.f);
        colors[ImGuiCol_TabDimmedSelected] = ImVec4(0.25f, 0.25f, 0.25f, 1.f);
        
        ImGui::StyleColorsDark();
        
        ImGui_ImplMetal_Init(device);
    }
    return self;
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return CGRectContainsPoint(_menuRect, point);
}

- (void)sendTouch:(NSSet<UITouch *> *)touches down:(bool)down {
    CGPoint p = [touches.anyObject locationInView:self];
    ImGuiIO &io = ImGui::GetIO();
    io.AddMouseSourceEvent(ImGuiMouseSource_TouchScreen);
    io.AddMousePosEvent(p.x, p.y);
    io.AddMouseButtonEvent(0, down);
}

- (void)touchesBegan:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e     { [self sendTouch:t down:true]; }
- (void)touchesMoved:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e     { [self sendTouch:t down:true]; }
- (void)touchesEnded:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e     { [self sendTouch:t down:false]; }
- (void)touchesCancelled:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e { [self sendTouch:t down:false]; }

- (void)mtkView:(MTKView *)view drawableSizeWillChange:(CGSize)size {}

- (void)drawInMTKView:(MTKView *)view {
    MTLRenderPassDescriptor *pass = view.currentRenderPassDescriptor;
    id<CAMetalDrawable> drawable = view.currentDrawable;
    if (!pass || !drawable || view.bounds.size.width <= 0) return;

    ImGuiIO &io = ImGui::GetIO();
    io.DisplaySize = ImVec2(view.bounds.size.width, view.bounds.size.height);
    float scale = view.drawableSize.width / view.bounds.size.width;
    io.DisplayFramebufferScale = ImVec2(scale, scale);
    CFTimeInterval now = CACurrentMediaTime();
    io.DeltaTime = _lastTime > 0 ? (float)MAX(now - _lastTime, 0.0001) : 1.0f / 60.0f;
    _lastTime = now;

    id<MTLCommandBuffer> buffer = [_queue commandBuffer];
    ImGui_ImplMetal_NewFrame(pass);
    ImGui::NewFrame();
    [self drawMenu];
    ImGui::Render();

    id<MTLRenderCommandEncoder> encoder = [buffer renderCommandEncoderWithDescriptor:pass];
    ImGui_ImplMetal_RenderDrawData(ImGui::GetDrawData(), buffer, encoder);
    [encoder endEncoding];
    [buffer presentDrawable:drawable];
    [buffer commit];
}

- (void)drawMenu {
    ImVec2 screen = ImGui::GetIO().DisplaySize;
    ImGui::SetNextWindowPos(ImVec2(screen.x * 0.5f, screen.y * 0.5f), ImGuiCond_FirstUseEver, ImVec2(0.5f, 0.5f));
    
    if (!_menuOpen)
    {
        ImGui::Begin("##button", nullptr, ImGuiWindowFlags_NoDecoration | ImGuiWindowFlags_AlwaysAutoResize);
        if (ImGui::Button("S2G")) _menuOpen = true;
    }
    else
    {
        ImGui::SetNextWindowSize(ImVec2(300, 200), ImGuiCond_FirstUseEver);
        ImGui::Begin("S2G Cheat", &_menuOpen);

        NSBundle *app = NSBundle.mainBundle;
        UIDevice *dev = UIDevice.currentDevice;
        ImGui::TextWrapped("Bundle: %s", app.bundleIdentifier.UTF8String ?: "-");
        NSString *version = [app objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
        ImGui::Text("Surum: %s", version.UTF8String ?: "-");
        ImGui::Text("iOS: %s", dev.systemVersion.UTF8String);
        ImGui::Text("Pil: %.0f%%", MAX(dev.batteryLevel, 0.0f) * 100.0f);
        ImGui::Text("Overlay FPS: %.0f", ImGui::GetIO().Framerate);
    }

    ImVec2 pos = ImGui::GetWindowPos(), size = ImGui::GetWindowSize();
    _menuRect = CGRectMake(pos.x, pos.y, size.x, size.y);
    ImGui::End();
}

@end
