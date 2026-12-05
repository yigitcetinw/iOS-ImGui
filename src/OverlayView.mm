#import "OverlayView.h"
#include "imgui.h"
#include "imgui_impl_metal.h"

@implementation OverlayView {
    id<MTLCommandQueue> _queue;
    CFTimeInterval _lastTime;
    CGRect _menuRect;
    bool ShowMenu;
    int MenuTab;
    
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
        
        ImGui::StyleColorsDark();
		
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
        
        ImGui_ImplMetal_Init(device);

        [self loadFont:io];
    }
    return self;
}

- (void)loadFont:(ImGuiIO &)io {
    NSString *docs = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
    NSString *docPath = [docs stringByAppendingPathComponent:@"calibri.ttf"];
    NSString *homePath = [NSHomeDirectory() stringByAppendingPathComponent:@"calibri.ttf"];

    NSArray<NSString *> *candidates = @[docPath, homePath];
    NSFileManager *fm = [NSFileManager defaultManager];

    for (NSString *path in candidates) {
        BOOL exists = [fm fileExistsAtPath:path];
        NSLog(@"[S2G] font candidate: %@ (exists=%d)", path, exists);
        if (!exists) continue;

        ImFont *font = io.Fonts->AddFontFromFileTTF(path.UTF8String, 18.0f);
        if (font) {
            io.FontDefault = font;
            NSLog(@"[S2G] font loaded OK: %@", path);
            return;
        } else {
            NSLog(@"[S2G] AddFontFromFileTTF FAILED: %@", path);
        }
    }

    NSLog(@"[S2G] font bulunamadi, default kullanilacak. Documents=%@", docs);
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
    
    if (!ShowMenu)
    {
        ImGui::Begin("##button", nullptr, ImGuiWindowFlags_NoDecoration | ImGuiWindowFlags_AlwaysAutoResize);
        if (ImGui::Button("S2G")) ShowMenu = true;
    }
    else
    {
        ImGui::SetNextWindowSize(ImVec2(300, 200), ImGuiCond_FirstUseEver);
        ImGui::Begin("S2G Cheat", &ShowMenu, ImGuiWindowFlags_NoCollapse);

        static const char* tabs[] = {"Home", "Visual", "Silent Aim", "Memory", "Settings"};
        constexpr int tabCount = IM_ARRAYSIZE(tabs);
        float buttonWidth = (ImGui::GetContentRegionAvail().x - ImGui::GetStyle().ItemSpacing.x * (tabCount - 1)) / tabCount;
        for (int i = 0; i < tabCount; i++)
        {
            if (i > 0) ImGui::SameLine();
            if (ImGui::Button(tabs[i], ImVec2(buttonWidth, 0.f)))
                MenuTab = i;
        }
        ImGui::Spacing();
        
        if (ImGui::BeginChild("##MenuChild", ImVec2(0.f, 0.f), true))
        {
            if (MenuTab == 0)
            {
                NSBundle *app = NSBundle.mainBundle;
                UIDevice *dev = UIDevice.currentDevice;

                // --- Oyun yollari ---
                NSString *home = NSHomeDirectory();
                NSString *docs = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
                NSString *fontPath = [docs stringByAppendingPathComponent:@"calibri.ttf"];
                BOOL fontExists = [[NSFileManager defaultManager] fileExistsAtPath:fontPath];

                ImGui::TextWrapped("Bundle: %s", app.bundleIdentifier.UTF8String ?: "-");
                NSString *version = [app objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
                ImGui::Text("Surum: %s", version.UTF8String ?: "-");
                ImGui::Text("iOS: %s", dev.systemVersion.UTF8String);
                ImGui::Text("Pil: %.0f%%", MAX(dev.batteryLevel, 0.0f) * 100.0f);
                ImGui::Text("Overlay FPS: %.0f", ImGui::GetIO().Framerate);

                ImGui::Separator();
                ImGui::TextColored(ImVec4(1.f, 0.4f, 0.4f, 1.f), "Paths");

                ImGui::TextWrapped("Home: %s", home.UTF8String);
                ImGui::TextWrapped("Documents: %s", docs.UTF8String);
                ImGui::TextWrapped("Font: %s", fontPath.UTF8String);

                if (fontExists)
                    ImGui::TextColored(ImVec4(0.f, 1.f, 0.f, 1.f), "Font dosyasi: VAR");
                else
                    ImGui::TextColored(ImVec4(1.f, 0.f, 0.f, 1.f), "Font dosyasi: YOK");
            }
            
            if (MenuTab == 1 || MenuTab == 2 || MenuTab == 3)
            {
                if (ImGui::BeginChild("##FunctionChild", ImVec2(ImGui::GetWindowSize().x * 0.25f, 0.f), true))
                {
                    if (MenuTab == 1)
                    {
                        ImGui::Text("Comming soon ESP");
                    }
                    else if (MenuTab == 2)
                    {
                        ImGui::Text("Comming soon Silent Aim");
				    }
				    else if (MenuTab == 3)
                    {
                        ImGui::Text("Comming soon Memory");
                    }
                }
                ImGui::EndChild();
                
                ImGui::SameLine();

                if (ImGui::BeginChild("##AdjustmentChild", ImVec2(0.f, 0.f), true))
                {
                    if (MenuTab == 0)
                    {
                        ImGui::Text("Comming soon ESP Settings");
                    }
                    else if (MenuTab == 1)
                    {
                        ImGui::Text("Comming soon Silent Aim Settings");
			        }
			        else if (MenuTab == 2)
                    {
                        ImGui::Text("Comming soon Memory Settings");
                    }
                }
                ImGui::EndChild();
            }
            
            
            if (MenuTab == 3)
            {
                if (ImGui::BeginChild("##SettingsChild", ImVec2(0.f, 72.f), true))
                {
                    ImGui::Text("Comming soon Settings");
                }
                ImGui::EndChild();

                float TextWidth = ImGui::CalcTextSize("Special Features").x;
                ImGui::SetCursorPosX((ImGui::GetWindowSize().x - TextWidth) / 2.f);
                ImGui::Text("Special Features");
                
                if (ImGui::BeginChild("##SpecialChild", ImVec2(0.f, 0.f), true))
                {
                    ImGui::Text("Comming soon Special Features");
                }
                ImGui::EndChild();
            }
        }
        ImGui::EndChild();
    }

    ImVec2 pos = ImGui::GetWindowPos(), size = ImGui::GetWindowSize();
    _menuRect = CGRectMake(pos.x, pos.y, size.x, size.y);
    ImGui::End();
}

@end
