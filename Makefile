SWIFT_BIN := $(shell xcrun --find swift 2>/dev/null || which swift)
PLUGIN_DIR := $(dir $(SWIFT_BIN))../lib/swift/host/plugins
TESTING_PLUGIN := $(PLUGIN_DIR)/testing/libTestingMacros.dylib

.PHONY: build run test app clean

build:
	swift build

run:
	swift run Qubit3D

# Command Line Tools-only setups don't pass the Swift Testing macro plugin
# to the compiler, so load it explicitly when the plugin is present;
# full-Xcode toolchains find it themselves and need no flag.
test:
	@if [ -f "$(TESTING_PLUGIN)" ]; then \
		swift test -Xswiftc -load-plugin-library -Xswiftc $(TESTING_PLUGIN); \
	else \
		swift test; \
	fi

# Build Qubit3D.app (release, ad-hoc signed) + zip/DMG into dist/.
app:
	./scripts/make_app.sh

clean:
	swift package clean
