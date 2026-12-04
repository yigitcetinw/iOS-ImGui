NAME     = ImGuiHelper
BUILD    = build
SDK      = $(shell xcrun --sdk iphoneos --show-sdk-path)
CXX      = $(shell xcrun --sdk iphoneos -f clang++)

SOURCES  = src/Main.mm src/OverlayView.mm \
           imgui/imgui.cpp imgui/imgui_draw.cpp imgui/imgui_tables.cpp \
           imgui/imgui_widgets.cpp imgui/backends/imgui_impl_metal.mm

CXXFLAGS = -arch arm64 -isysroot $(SDK) -miphoneos-version-min=14.0 \
           -std=c++17 -fobjc-arc -O2 -Iimgui -Iimgui/backends -Isrc

LDFLAGS  = -dynamiclib -install_name @executable_path/$(NAME).dylib \
           -framework Foundation -framework UIKit -framework Metal \
           -framework MetalKit -framework QuartzCore -framework CoreGraphics

all: $(BUILD)/$(NAME).dylib

$(BUILD)/$(NAME).dylib: $(SOURCES) src/OverlayView.h
	mkdir -p $(BUILD)
	$(CXX) $(CXXFLAGS) $(LDFLAGS) $(SOURCES) -o $@
	codesign -f -s - $@

clean:
	rm -rf $(BUILD)
