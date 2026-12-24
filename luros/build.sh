#!/bin/sh
set -eu
: "${LUROS_PACKAGE_DIR:?run this through luros_project_build}"
: "${LUROS_PROJECT_ROOT:?}" "${LUROS_BOOTSTRAP:?}" "${LUROS_ARCHITECTURE:?}"
: "${LUROS_BUILD_ID:?}" "${TMPDIR:?}"
: "${LUROS_PREFIX?}" # set, and empty on roothide
stage="$(mktemp -d "${TMPDIR:?}stage.XXXXXX")"
trap 'rm -rf -- "${stage:?}"' EXIT

ROOT="$LUROS_PROJECT_ROOT"
cd "$ROOT"

case "$LUROS_BOOTSTRAP" in
    roothide)
        SUBSTRATE_TBD="$ROOT/Support/lib/libsubstrate-roothide.tbd"
        BOOT_DEFS="-DLUROS_BOOTSTRAP_ROOTHIDE=1 -DJBO_ROOTHIDE=1"
        ARCHS="arm64e"
        RPATH=""
        ;;
    rootless)
        SUBSTRATE_TBD="$ROOT/Support/lib/libsubstrate-rootless.tbd"
        BOOT_DEFS="-DLUROS_BOOTSTRAP_ROOTLESS=1 -DJBO_ROOTLESS=1"
        ARCHS="arm64 arm64e"
        RPATH="-Wl,-rpath,/var/jb/Library/Frameworks"
        ;;
    *)
        echo "unsupported bootstrap: $LUROS_BOOTSTRAP" >&2
        exit 1
        ;;
esac

SRC="Organizer/Sources"
OBJ="$stage/obj"
mkdir -p "$OBJ"
PREFS_TBD="$ROOT/Organizer/Frameworks/Preferences.framework/Preferences.tbd"

compile_slice() {
    arch="$1"
    slice="$stage/JBOOrganizer-$arch"
    objs=""
    for f in Tweak JBOCore JBOListController JBOItemEditor JBOEntryEditor JBOControls JBOSettingsController; do
        o="$OBJ/$f-$arch.o"
        clang -c -arch "$arch" -Os -fobjc-arc -fobjc-exceptions -fvisibility=hidden \
            -I. -I"$SRC" -I"$ROOT/Support/include" \
            $BOOT_DEFS \
            -DLUROS_PACKAGE_ID=\"com.xx.simpleorganizer\" \
            -DLUROS_VERSION=\"2.1.1\" \
            -DLUROS_BUILD_ID=\"$LUROS_BUILD_ID\" \
            -Wno-deprecated-declarations -Wno-unused-parameter -Wno-unused-function \
            "$SRC/$f.m" -o "$o"
        objs="$objs $o"
    done
    o="$OBJ/JBOOrder-$arch.o"
    clang -c -arch "$arch" -Os -I"$SRC" "$SRC/JBOOrder.c" -o "$o"
    objs="$objs $o"

    clang -arch "$arch" -dynamiclib -install_name "@rpath/JBOOrganizer.dylib" -o "$slice" $objs \
        -framework UIKit -framework Foundation -framework CoreFoundation \
        -framework CoreGraphics -framework QuartzCore -framework CoreImage \
        -framework PhotosUI -framework UniformTypeIdentifiers -framework ImageIO \
        "$PREFS_TBD" "$SUBSTRATE_TBD" $RPATH

    clang -arch "$arch" -Os -fobjc-arc -o "$stage/jbowifihelper-$arch" \
        "$SRC/JBOWiFiHelper.m" -framework Foundation -framework CoreFoundation
}

first=1
multi=0
for arch in $ARCHS; do
    compile_slice "$arch"
    if [ "$first" = 1 ]; then
        first=0
        cp "$stage/JBOOrganizer-$arch" "$stage/JBOOrganizer.dylib"
        cp "$stage/jbowifihelper-$arch" "$stage/jbowifihelper"
    else
        if [ "$multi" = 0 ]; then
            lipo -create "$stage/JBOOrganizer.dylib" "$stage/JBOOrganizer-$arch" -output "$stage/JBOOrganizer.fat"
            mv "$stage/JBOOrganizer.fat" "$stage/JBOOrganizer.dylib"
            lipo -create "$stage/jbowifihelper" "$stage/jbowifihelper-$arch" -output "$stage/jbowifihelper.fat"
            mv "$stage/jbowifihelper.fat" "$stage/jbowifihelper"
            multi=1
        else
            lipo -create "$stage/JBOOrganizer.dylib" "$stage/JBOOrganizer-$arch" -output "$stage/JBOOrganizer.fat"
            mv "$stage/JBOOrganizer.fat" "$stage/JBOOrganizer.dylib"
            lipo -create "$stage/jbowifihelper" "$stage/jbowifihelper-$arch" -output "$stage/jbowifihelper.fat"
            mv "$stage/jbowifihelper.fat" "$stage/jbowifihelper"
        fi
    fi
done
ldid -S "$stage/JBOOrganizer.dylib"
ldid -S"$ROOT/Organizer/JBOWiFiHelper.entitlements" "$stage/jbowifihelper"

PKG="$stage/root"
mkdir -p "$PKG$LUROS_PREFIX/Library/MobileSubstrate/DynamicLibraries"
mkdir -p "$PKG$LUROS_PREFIX/Library/Application Support/JBOOrganizer"
mkdir -p "$PKG$LUROS_PREFIX/Library/PreferenceLoader/Preferences"
mkdir -p "$PKG$LUROS_PREFIX/usr/bin"
mkdir -p "$PKG/DEBIAN"

cp "$stage/JBOOrganizer.dylib" "$PKG$LUROS_PREFIX/Library/MobileSubstrate/DynamicLibraries/JBOOrganizer.dylib"
cp "$stage/jbowifihelper" "$PKG$LUROS_PREFIX/usr/bin/jbowifihelper"
cp "Organizer/JBOOrganizer.plist" "$PKG$LUROS_PREFIX/Library/MobileSubstrate/DynamicLibraries/JBOOrganizer.plist"
cp "Organizer/layout/Library/Application Support/JBOOrganizer/icon.png" "$PKG$LUROS_PREFIX/Library/Application Support/JBOOrganizer/icon.png"
cp "Organizer/layout/Library/Application Support/JBOOrganizer/icon@2x.png" "$PKG$LUROS_PREFIX/Library/Application Support/JBOOrganizer/icon@2x.png"
cp "Organizer/layout/Library/Application Support/JBOOrganizer/icon@3x.png" "$PKG$LUROS_PREFIX/Library/Application Support/JBOOrganizer/icon@3x.png"
cp "Organizer/layout/Library/Application Support/JBOOrganizer/PackageIcon.png" "$PKG$LUROS_PREFIX/Library/Application Support/JBOOrganizer/PackageIcon.png"
cp "Organizer/layout/Library/Application Support/JBOOrganizer/PackageIcon@2x.png" "$PKG$LUROS_PREFIX/Library/Application Support/JBOOrganizer/PackageIcon@2x.png"
cp "Organizer/layout/Library/Application Support/JBOOrganizer/PackageIcon@3x.png" "$PKG$LUROS_PREFIX/Library/Application Support/JBOOrganizer/PackageIcon@3x.png"
cp "Organizer/layout/Library/Application Support/JBOOrganizer/Plugins.png" "$PKG$LUROS_PREFIX/Library/Application Support/JBOOrganizer/Plugins.png"
cp "Organizer/layout/Library/Application Support/JBOOrganizer/Plugins@2x.png" "$PKG$LUROS_PREFIX/Library/Application Support/JBOOrganizer/Plugins@2x.png"
cp "Organizer/layout/Library/Application Support/JBOOrganizer/Plugins@3x.png" "$PKG$LUROS_PREFIX/Library/Application Support/JBOOrganizer/Plugins@3x.png"
cp "Organizer/layout/Library/Application Support/JBOOrganizer/Apps.png" "$PKG$LUROS_PREFIX/Library/Application Support/JBOOrganizer/Apps.png"
cp "Organizer/layout/Library/Application Support/JBOOrganizer/Apps@2x.png" "$PKG$LUROS_PREFIX/Library/Application Support/JBOOrganizer/Apps@2x.png"
cp "Organizer/layout/Library/Application Support/JBOOrganizer/Apps@3x.png" "$PKG$LUROS_PREFIX/Library/Application Support/JBOOrganizer/Apps@3x.png"
cp "Organizer/layout/Library/PreferenceLoader/Preferences/JBOOrganizer.plist" "$PKG$LUROS_PREFIX/Library/PreferenceLoader/Preferences/JBOOrganizer.plist"

sed -e "s/^Architecture:.*/Architecture: $LUROS_ARCHITECTURE/" "Organizer/control" > "$PKG/DEBIAN/control"
chmod 0755 "$PKG$LUROS_PREFIX/Library/MobileSubstrate/DynamicLibraries/JBOOrganizer.dylib"
chmod 0755 "$PKG$LUROS_PREFIX/usr/bin/jbowifihelper"

dpkg-deb -b --root-owner-group "$PKG" "$LUROS_PACKAGE_DIR"
