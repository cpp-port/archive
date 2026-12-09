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

