CONFIG ?= debug
APP := build/Murmur.app
# Deferred (=) so target-specific CONFIG overrides (e.g. `install`) re-expand it.
BIN = .build/$(CONFIG)/Murmur
# Stable identity so TCC permissions (Accessibility, Microphone) survive
# rebuilds — ad-hoc signing gets a new cdhash every build and macOS treats
# each build as a different app. Team 5TPNXNTCZJ (Apple Development:
# hubin.dev@gmail.com) — must match DEVELOPMENT_TEAM in project.yml so the
# Xcode and CLI builds share one TCC identity.
SIGN_IDENTITY ?= 2DFC40AA239934C31B4D28816B9BDBA39DBB71C4
BUNDLE_ID ?= com.ohubin.murmur

.PHONY: build app run clean icon install

build:
	swift build -c $(CONFIG)

app: build
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	cp $(BIN) $(APP)/Contents/MacOS/Murmur
	cp Support/Murmur.icns $(APP)/Contents/Resources/Murmur.icns
	sed 's/$$(PRODUCT_BUNDLE_IDENTIFIER)/$(BUNDLE_ID)/' Support/Info.plist > $(APP)/Contents/Info.plist
	codesign --force --sign $(SIGN_IDENTITY) -o runtime --entitlements Support/Murmur.entitlements $(APP)
	@echo "Built $(APP)"

# Regenerate Support/Murmur.icns from the in-app CatGlyph mascot.
icon:
	rm -rf build/Murmur.iconset && mkdir -p build/Murmur.iconset
	swiftc -swift-version 6 -default-isolation MainActor -parse-as-library \
		scripts/render-icon.swift Sources/Murmur/CatIcon.swift -o build/render-icon
	OUT=build/Murmur.iconset build/render-icon
	iconutil -c icns build/Murmur.iconset -o Support/Murmur.icns
	@echo "Built Support/Murmur.icns"

run: app
	-killall Murmur 2>/dev/null
	open $(APP)

# Build an optimized Release and install it into /Applications. TCC grants
# survive because the bundle id and signing identity are unchanged.
install: CONFIG = release
install: app
	-killall Murmur 2>/dev/null
	rm -rf /Applications/Murmur.app
	cp -R $(APP) /Applications/Murmur.app
	/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister -f /Applications/Murmur.app
	@echo "Installed /Applications/Murmur.app"

clean:
	rm -rf .build build
