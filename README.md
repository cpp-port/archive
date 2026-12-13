# archive External Build (Windows)

Standalone CMake formula for building `libarchive` 3.8.11 as a shared library on Windows using the `external_build.txt` scheme, modeled after `port/external_build/openssl` and `port/external_build/ffmpeg`.

Legacy repository contents (libarchive 3.9.0dev submodule + ca2 vcxproj; the third-party `archive` submodule was removed because the formula downloads the verified upstream release) are preserved under `_collection/`.

Outputs are normalized to the package name: `archive.dll`, `archive.lib` (MSVC) / `libarchive.dll.a` (MinGW) and `archive.pdb` (MSVC Debug).

## Presets

- `windows-debug` / `windows-release`: Recent Windows (MSVC, Ninja)
- `xp-debug` / `xp-release`: Windows XP / ReactOS (`__REACTOS__=ON`, 32-bit MinGW MSVCRT)

## Layout

- Downloads: `<project_root>/../operating_system/external_build/.downloads/archive`
- Verified source: `<project_root>/../operating_system/external_build/archive`
- Build tree: `<project_root>/../operating_system/external_build/.build/archive/<toolchain>/<architecture>/<configuration>`
- Staged outputs: `<project_root>/../operating_system/storage-windows/<architecture>/<configuration>/{include,library,binary}`

## Usage

```powershell
cmake --preset windows-debug
cmake --build --preset windows-debug
```

Or via `application_build_helper`:

```powershell
application_build_helper --build port/base/archive x64 Debug
```

## Dependencies

zlib and bzip2 are linked from `storage-windows/<architecture>/<configuration>` when `port/base/zlib` and `port/base/bzip2` were built/installed first; otherwise they are disabled. Windows CNG (`bcrypt`) provides crypto. Other optional codecs (lzma, zstd, lz4, xml, openssl, iconv) are disabled.


## macOS Xcode provisioning prototype

Open `archive.xcodeproj` and build the `libarchive` scheme, or run this command
from the package directory:

```sh
xcodebuild -project archive.xcodeproj -scheme libarchive -configuration Release \
  -destination 'generic/platform=macOS' ARCHS="$(uname -m)" build
```

The native dynamic library target runs `application_build_helper --install port/base/archive`
by default. It calls `--build port/base/archive` when
`<workspace>/../operating_system/build-storage-macos.txt` exists. The helper
receives the Xcode configuration and architecture profile. For a universal
build, it provisions both architectures together as `arm64-x86_64`. The
script copies the dylib to `$(CONFIGURATION_BUILD_DIR)`. The target checks
the marker on every build.

To use the library from another Xcode project, add `archive.xcodeproj`,
then add the `archive` target under **Target Dependencies** and select
`libarchive.dylib` from the subproject’s **Products** group in **Link Binary
With Libraries**. Add the sibling operating system’s `<configuration>/include`
directory to the consumer’s header search paths. App targets can copy and sign
the dylib in **Embed Libraries** and set a runtime search path for that location.

The six base ports share `../xcode/ExternalLibrary.xcconfig` and the helper
script. Xcode tracks the native product, and the script provides the dylib
built or installed by the helper.

Install mode requires a published macOS ZIP for the selected profile. For a
local build, use a helper with macOS archive support, CMake 3.24 or newer, and
the macOS SDK. Create `<workspace>/../operating_system/build-storage-macos.txt`
and build the Xcode scheme, or run the same build directly from the workspace:

```sh
../operating_system/tool/bin/application_build_helper --build port/base/archive \
  "$(uname -m)" Release --operating-system=macos \
  "--store-root=$PWD/../operating_system/external_build/.store"
```

The macOS formula verifies the pinned upstream archive before building. Under
`<workspace>/../operating_system/external_build`, it caches downloads in
`.downloads/archive`, extracts sources into `archive`, and builds in
`.build/archive/macos/<architecture>/<configuration>`. The helper stages the
dylib in both `binary` and `library`, and the public headers in `include`,
under `<workspace>/../operating_system/<configuration>`. That directory also
contains `.installed/port/base/archive.installation` and `install_database.txt`.
Each configuration has one installed dylib. Building for a different
architecture replaces that configuration’s installed copy. A universal build
supplies both slices in one installation. The Xcode target writes the package
ZIP to `external_build/.store` by default, configurable via `PORT_STORE_ROOT`.
The dylib uses `@rpath/libarchive.dylib` as its install name.
