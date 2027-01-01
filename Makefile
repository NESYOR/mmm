APP = build/MultiMagicMouse.app
SOURCES = Sources/Main.m Sources/Sensitivity.m Sources/Mouse.m Sources/Swipe.c

.PHONY: app run test
app: $(APP)/Contents/MacOS/MultiMagicMouse

$(APP)/Contents/MacOS/MultiMagicMouse: $(SOURCES) Sources/Mouse.h Sources/Sensitivity.h Sources/Swipe.h Info.plist Resources/Mouse.icns Makefile
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	cp Info.plist $(APP)/Contents/
	cp Resources/Mouse.icns $(APP)/Contents/Resources/
	xcrun clang -Wall -fobjc-arc -mmacosx-version-min=13.0 $(SOURCES) \
		-framework Cocoa -framework ApplicationServices -framework UniformTypeIdentifiers -o $@
	codesign --force --sign - $(APP)

run: app
	open $(APP)

test:
	mkdir -p build
	$(CC) -std=c11 -Wall -Wextra -Werror Tests/Swipe.c Sources/Swipe.c -lm -o build/swipe-tests
	./build/swipe-tests
