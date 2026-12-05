#import "OverlayView.h"
#include "imgui.h"
#include "imgui_impl_metal.h"
#include <vector>
#include <string>
#include <algorithm>

@implementation OverlayView {
    id<MTLCommandQueue> _queue;
    CFTimeInterval _lastTime;
    CGRect _menuRect;
    bool ShowMenu;
    int MenuTab;
    
    // Font Yöneticisi Değişkenleri
    NSMutableArray<NSString*> *_availableFonts;
    NSString *_currentFontPath;
    char _fontSearchBuffer[128];
    bool _fontLoaded;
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
        _fontLoaded = false;
        memset(_fontSearchBuffer, 0, sizeof(_fontSearchBuffer));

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
        colors[ImGuiCol_SliderGrab] = ImVec4(1.f, 0.f, 0.f, 1.f);
        colors[ImGuiCol_SliderGrabActive] = ImVec4(1.f, 0.f, 0.f, 1.f);
        colors[ImGuiCol_Button] = ImVec4(0.2f, 0.2f, 0.2f, 1.f);
        colors[ImGuiCol_ButtonHovered] = ImVec4(0.4f, 0.4f, 0.4f, 1.f);
        colors[ImGuiCol_ButtonActive] = ImVec4(0.4f, 0.4f, 0.4f, 1.f);
        
        ImGui_ImplMetal_Init(device);

        // Fontları Tara ve Varsayılanı Yükle
        [self scanSystemFonts];
        
        // Menü açıldığında boş kalmasın diye ilk fontu yükle (San Francisco genelde ilk sıradadır)
        if (_availableFonts.count > 0) {
            [self applyFont:[_availableFonts objectAtIndex:0]];
        } else {
            io.Fonts->AddFontDefault();
        }
    }
    return self;
}

// Sistemdeki Tüm Fontları Bulan Fonksiyon
- (void)scanSystemFonts {
    _availableFonts = [NSMutableArray array];
    NSArray *searchPaths = @[
        @"/System/Library/Fonts",
        @"/System/Library/Fonts/Core",
        @"/System/Library/Fonts/CoreAddition",
        @"/Library/Fonts"
    ];
    
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *dir in searchPaths) {
        NSDirectoryEnumerator *enumerator = [fm enumeratorAtPath:dir];
        NSString *file;
        while ((file = [enumerator nextObject])) {
            NSString *ext = [file pathExtension].lowercaseString;
            if ([ext isEqualToString:@"ttf"] || [ext isEqualToString:@"otf"] || [ext isEqualToString:@"ttc"]) {
                NSString *fullPath = [dir stringByAppendingPathComponent:file];
                [_availableFonts addObject:fullPath];
            }
        }
    }
    // Alfabetik sırala
    [_availableFonts sortUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    NSLog(@"[S2G] Toplam %lu sistem fontu bulundu.", (unsigned long)_availableFonts.count);
}

// Seçilen Fontu ImGui'ye Uygulayan Fonksiyon
- (void)applyFont:(NSString *)path {
    if ([path isEqualToString:_currentFontPath] && _fontLoaded) return; // Zaten yüklüyse geç

    NSData *fontData = [NSData dataWithContentsOfFile:path];
    if (!fontData || fontData.length == 0) return;

    // Fontun RAM'de kalıcı olmasını sağla (ImGui arkaplanda bu belleği okur)
    static std::vector<unsigned char> fontBuffer;
    fontBuffer.assign((const unsigned char*)fontData.bytes, (const unsigned char*)fontData.bytes + fontData.length);

    ImGuiIO &io = ImGui::GetIO();
    
    // Eski fontları temizle ve doku belleğini sıfırla
    io.Fonts->Clear();
    ImGui_ImplMetal_DestroyFontsTexture(); 

    ImFontConfig config;
    config.FontDataOwnedByAtlas = false;
    config.OversampleH = 2;
    config.OversampleV = 2;

    // Türkçe karakter aralığı
    ImVector<ImWchar> ranges;
    ImFontGlyphRangesBuilder builder;
    builder.AddRanges(io.Fonts->GetGlyphRangesDefault());
    builder.AddRanges(io.Fonts->GetGlyphRangesTurkish());
    builder.BuildRanges(&ranges);

    // Fontu 18.0f boyutunda yükle
    ImFont *font = io.Fonts->AddFontFromMemoryTTF((void*)fontBuffer.data(), (int)fontBuffer.size(), 18.0f, &config, ranges.Data);
    
    if (font) {
        io.FontDefault = font;
        io.Fonts->Build();
        _fontLoaded = true;
        _currentFontPath = [path copy];
        NSLog(@"[S2G] Font basariyla degistirildi: %@", path);
    } else {
        // Eğer font bozuksa (bazı .ttc dosyaları) varsayılana dön
        io.FontDefault = io.Fonts->AddFontDefault();
        io.Fonts->Build();
        _fontLoaded = false;
        NSLog(@"[S2G] Font yuklenemedi, varsayilan kullaniliyor: %@", path);
    }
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
        ImGui::SetNextWindowSize(ImVec2(400, 300), ImGuiCond_FirstUseEver); // Menüyü biraz daha büyüttüm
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
                ImGui::TextWrapped("Bundle: %s", app.bundleIdentifier.UTF8String ?: "-");
                NSString *version = [app objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
                ImGui::Text("Surum: %s", version.UTF8String ?: "-");
                ImGui::Text("iOS: %s", dev.systemVersion.UTF8String);
                ImGui::Text("Pil: %.0f%%", MAX(dev.batteryLevel, 0.0f) * 100.0f);
                ImGui::Text("Overlay FPS: %.0f", ImGui::GetIO().Framerate);
            }
            
            if (MenuTab == 1 || MenuTab == 2 || MenuTab == 3)
            {
                if (ImGui::BeginChild("##FunctionChild", ImVec2(ImGui::GetWindowSize().x * 0.35f, 0.f), true))
                {
                    if (MenuTab == 1) ImGui::Text("ESP");
                    else if (MenuTab == 2) ImGui::Text("Silent Aim");
                    else if (MenuTab == 3) ImGui::Text("Memory");
                }
                ImGui::EndChild();
                
                ImGui::SameLine();

                if (ImGui::BeginChild("##AdjustmentChild", ImVec2(0.f, 0.f), true))
                {
                    ImGui::Text("Settings coming soon...");
                }
                ImGui::EndChild();
            }
            
            // --- AYARLAR VE FONT SEÇİM SEKMESİ ---
            if (MenuTab == 4) 
            {
                ImGui::Text("Sistem Fontlari");
                ImGui::Separator();
                
                // Arama Çubuğu
                ImGui::InputTextWithHint("##search", "Font ara (örn: Helvetica, Arial)...", _fontSearchBuffer, IM_ARRAYSIZE(_fontSearchBuffer));
                ImGui::Spacing();

                std::string searchLower = _fontSearchBuffer;
                std::transform(searchLower.begin(), searchLower.end(), searchLower.begin(), ::tolower);

                // Font Listesi (Kaydırılabilir Alan)
                if (ImGui::BeginChild("##FontList", ImVec2(0.f, 0.f), true))
                {
                    for (NSString *path in _availableFonts) {
                        std::string pathStr = path.lastPathComponent.UTF8String;
                        std::string pathLower = pathStr;
                        std::transform(pathLower.begin(), pathLower.end(), pathLower.begin(), ::tolower);

                        // Arama filtresine uyuyorsa göster
                        if (searchLower.empty() || pathLower.find(searchLower) != std::string::npos) {
                            bool isSelected = [path isEqualToString:_currentFontPath];
                            
                            if (ImGui::Selectable(pathStr.c_str(), isSelected)) {
                                [self applyFont:path]; // Tıklanınca fontu değiştir
                            }
                            
                            if (isSelected) {
                                ImGui::SetItemDefaultFocus();
                            }
                        }
                    }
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
