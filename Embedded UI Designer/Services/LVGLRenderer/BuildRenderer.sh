#!/bin/sh
set -eu

# Xcode allows scratch files under TEMP_DIR. Declared outputs in DerivedSources
# are individual paths and do not grant access to files created inside them.
work="$TEMP_DIR/LVGLPreviewRenderer"
output="$SCRIPT_OUTPUT_FILE_0"
archive="$SCRIPT_INPUT_FILE_4"
mkdir -p "$work" "$(dirname "$output")"
cd "$work"

if [ ! -f source.stamp ] || [ "$archive" -nt source.stamp ]; then
    rm -rf lvgl objects
    mkdir lvgl
    /usr/bin/tar -xzf "$archive" -C lvgl
    touch source.stamp
fi

copy_changed() {
    if ! cmp -s "$1" "$2"; then
        cp "$1" "$2"
    fi
}

copy_changed "$SCRIPT_INPUT_FILE_1" Renderer.m
copy_changed "$SCRIPT_INPUT_FILE_2" lv_conf.h
copy_changed "$SCRIPT_INPUT_FILE_3" Renderer.entitlements

cat > Makefile <<'MAKE'
CPPFLAGS = -I. -Ilvgl -DLV_CONF_INCLUDE_SIMPLE -DLV_KCONFIG_IGNORE -DLV_LVGL_H_INCLUDE_SIMPLE
FLAGS = -arch $(TARGET_ARCH) -isysroot "$(RENDERER_SDK)" -mmacosx-version-min=$(RENDERER_DEPLOYMENT_TARGET)
CFLAGS = -std=gnu17 -O2 -MMD -MP
SOURCES := $(shell /usr/bin/find lvgl/src -name '*.c')
OBJECTS := $(patsubst %.c,objects/$(TARGET_ARCH)/%.o,$(SOURCES))
RENDERER := objects/$(TARGET_ARCH)/Renderer.o

objects/$(TARGET_ARCH)/LVGLPreviewRenderer: $(OBJECTS) $(RENDERER)
	@"$(CC)" $(FLAGS) -framework Foundation $^ -o "$@"

objects/$(TARGET_ARCH)/%.o: %.c
	@/bin/mkdir -p "$(@D)"
	@"$(CC)" $(FLAGS) $(CPPFLAGS) $(CFLAGS) -c "$<" -o "$@"

$(RENDERER): Renderer.m
	@/bin/mkdir -p "$(@D)"
	@"$(CC)" $(FLAGS) $(CPPFLAGS) $(CFLAGS) -fobjc-arc -c "$<" -o "$@"

-include $(OBJECTS:.o=.d) $(RENDERER:.o=.d)
MAKE

set --
for architecture in $ARCHS; do
    /usr/bin/make -j 8 CC="${TOOLCHAIN_DIR}/usr/bin/clang" TARGET_ARCH="$architecture" \
        RENDERER_SDK="$SDKROOT" RENDERER_DEPLOYMENT_TARGET="$MACOSX_DEPLOYMENT_TARGET"
    set -- "$@" "objects/$architecture/LVGLPreviewRenderer"
done

# codesign needs a temporary sibling file, so sign before copying into the bundle.
helper="$work/LVGLPreviewRenderer"
/usr/bin/lipo -create "$@" -output "$helper"
if [ "${CODE_SIGNING_ALLOWED:-YES}" = YES ]; then
    set --
    if [ "${ENABLE_HARDENED_RUNTIME:-NO}" = YES ]; then
        set -- --options runtime
    fi
    /usr/bin/codesign "$@" --force --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" \
        --identifier "${PRODUCT_BUNDLE_IDENTIFIER}.LVGLPreviewRenderer" \
        --entitlements Renderer.entitlements "$helper"
fi
/bin/cp -p "$helper" "$output"
