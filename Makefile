APP = build/MultiMagicMouse.app
SOURCES = Sources/Main.m Sources/Sensitivity.m Sources/Mouse.m Sources/Swipe.c
EXECUTABLE = $(APP)/Contents/MacOS/MultiMagicMouse
RESOURCES = $(APP)/Contents/Resources

.PHONY: app run test
app: $(APP)/Contents/_CodeSignature/CodeResources

$(EXECUTABLE): $(SOURCES) Sources/Mouse.h Sources/Sensitivity.h Sources/Swipe.h Makefile
	mkdir -p $(@D)
	xcrun clang -Wall -fobjc-arc -mmacosx-version-min=13.0 $(SOURCES) \
		-framework Cocoa -framework ApplicationServices -framework UniformTypeIdentifiers -o $@

$(APP)/Contents/Info.plist: Info.plist
	mkdir -p $(@D)
	cp $< $@

$(RESOURCES)/%: Resources/%
	mkdir -p $(@D)
	cp $< $@

$(APP)/Contents/_CodeSignature/CodeResources: $(EXECUTABLE) $(APP)/Contents/Info.plist $(RESOURCES)/Mouse.icns $(RESOURCES)/MenuMouse.png
	codesign --force --sign - $(APP)
	touch $(APP)

run: app
	$(EXECUTABLE) --quit-running-copy
	open $(APP)

test:
	mkdir -p build
	$(CC) -std=c11 -Wall -Wextra -Werror Tests/Swipe.c Sources/Swipe.c -lm -o build/swipe-tests
	./build/swipe-tests
