include("${SETTINGS_FILE}")

if(PHASE STREQUAL "configure")
    file(MAKE_DIRECTORY "${BINARY_DIR}")
    # Normalize the upstream shared target (archive) to archive.dll /
    # archive.lib / archive.pdb without touching upstream sources.
    set(override_file "${BINARY_DIR}/normalize-archive-output.cmake")
    file(WRITE "${override_file}" [=[
if(MSVC)
    set(_archive_import_prefix "")
else()
    set(_archive_import_prefix "lib")
endif()
function(_normalize_archive_output_name)
    if(TARGET archive)
        set_target_properties(archive PROPERTIES
            OUTPUT_NAME "archive"
            RUNTIME_OUTPUT_NAME "archive"
            ARCHIVE_OUTPUT_NAME "archive"
            PDB_NAME "archive"
            DEBUG_POSTFIX ""
            RELEASE_POSTFIX ""
            PREFIX ""
            IMPORT_PREFIX "${_archive_import_prefix}"
            SUFFIX ".dll")
    endif()
endfunction()
cmake_language(DEFER CALL _normalize_archive_output_name)
]=])
    set(configure_args
        -G Ninja
        "-DCMAKE_BUILD_TYPE=${CMAKE_BUILD_TYPE}"
        "-DCMAKE_INSTALL_PREFIX=${ARCHIVE_INSTALL_DIR}"
        "-DCMAKE_PROJECT_libarchive_INCLUDE=${override_file}"
        "-DBUILD_SHARED_LIBS=ON"
        "-DENABLE_WERROR=OFF"
        "-DENABLE_TEST=OFF"
        "-DENABLE_TAR=OFF"
        "-DENABLE_CPIO=OFF"
        "-DENABLE_CAT=OFF"
        "-DENABLE_UNZIP=OFF"
        "-DENABLE_INSTALL=ON"
        "-DENABLE_CNG=ON"
        "-DENABLE_OPENSSL=OFF"
        "-DENABLE_MBEDTLS=OFF"
        "-DENABLE_NETTLE=OFF"
        "-DENABLE_LIBB2=OFF"
        "-DENABLE_LZ4=OFF"
        "-DENABLE_LZO=OFF"
        "-DENABLE_LZMA=OFF"
        "-DENABLE_ZSTD=OFF"
        "-DENABLE_LIBXML2=OFF"
        "-DENABLE_EXPAT=OFF"
        "-DENABLE_PCREPOSIX=OFF"
        "-DENABLE_PCRE2POSIX=OFF"
        "-DENABLE_LIBGCC=OFF"
        "-DPOSIX_REGEX_LIB=NONE"
        "-DENABLE_ICONV=OFF"
        "-DENABLE_ACL=OFF"
        "-DENABLE_XATTR=OFF")

    # zlib / bzip2 from storage (built by port/base/zlib and port/base/bzip2).
    if(MSVC)
        set(zlib_library "${ARCHIVE_DEPENDENCY_DIR}/library/zlib.lib")
        set(bzip2_library "${ARCHIVE_DEPENDENCY_DIR}/library/bzip2.lib")
    else()
        set(zlib_library "${ARCHIVE_DEPENDENCY_DIR}/library/libzlib.dll.a")
        set(bzip2_library "${ARCHIVE_DEPENDENCY_DIR}/library/libbzip2.dll.a")
    endif()
    if(EXISTS "${zlib_library}" AND EXISTS "${ARCHIVE_DEPENDENCY_DIR}/include/zlib.h")
        message(STATUS "libarchive: using zlib from ${ARCHIVE_DEPENDENCY_DIR}")
        list(APPEND configure_args "-DENABLE_ZLIB=ON"
            "-DZLIB_INCLUDE_DIR=${ARCHIVE_DEPENDENCY_DIR}/include"
            "-DZLIB_LIBRARY=${zlib_library}")
    else()
        message(STATUS "libarchive: zlib not staged; building without zlib")
        list(APPEND configure_args "-DENABLE_ZLIB=OFF")
    endif()
    if(EXISTS "${bzip2_library}" AND EXISTS "${ARCHIVE_DEPENDENCY_DIR}/include/bzlib.h")
        message(STATUS "libarchive: using bzip2 from ${ARCHIVE_DEPENDENCY_DIR}")
        list(APPEND configure_args "-DENABLE_BZip2=ON"
            "-DBZIP2_INCLUDE_DIR=${ARCHIVE_DEPENDENCY_DIR}/include"
            "-DBZIP2_LIBRARY_RELEASE=${bzip2_library}"
            "-DBZIP2_LIBRARY_DEBUG=${bzip2_library}")
    else()
        message(STATUS "libarchive: bzip2 not staged; building without bzip2")
        list(APPEND configure_args "-DENABLE_BZip2=OFF")
    endif()

    foreach(name IN ITEMS CMAKE_C_COMPILER CMAKE_RC_COMPILER CMAKE_MAKE_PROGRAM)
        if(${name})
            list(APPEND configure_args "-D${name}=${${name}}")
        endif()
    endforeach()
    if(MSVC)
        if(CMAKE_BUILD_TYPE STREQUAL "Debug")
            list(APPEND configure_args "-DCMAKE_C_FLAGS_DEBUG=/MDd /Zi /Ob0 /Od /RTC1")
            list(APPEND configure_args "-DCMAKE_SHARED_LINKER_FLAGS_DEBUG=/DEBUG")
        else()
            list(APPEND configure_args "-DCMAKE_C_FLAGS_RELEASE=/MD /O2 /Ob2 /DNDEBUG")
        endif()
    endif()
    execute_process(
        COMMAND "${CMAKE_COMMAND}" -S "${SOURCE_DIR}" -B "${BINARY_DIR}" ${configure_args}
        RESULT_VARIABLE result)
    if(NOT result EQUAL 0)
        message(FATAL_ERROR "libarchive configure failed with exit code ${result}")
    endif()
elseif(PHASE STREQUAL "build")
    execute_process(
        COMMAND "${CMAKE_COMMAND}" --build "${BINARY_DIR}" --target archive --parallel "${ARCHIVE_JOBS}"
        RESULT_VARIABLE result)
    if(NOT result EQUAL 0)
        message(FATAL_ERROR "libarchive build failed with exit code ${result}")
    endif()
elseif(PHASE STREQUAL "install")
    # Install only what the shared formula needs; the upstream install rule
    # also installs archive_static, which this formula does not build.
    file(MAKE_DIRECTORY "${ARCHIVE_INSTALL_DIR}/include" "${ARCHIVE_INSTALL_DIR}/lib" "${ARCHIVE_INSTALL_DIR}/bin")
    file(GLOB_RECURSE built_dll "${BINARY_DIR}/archive.dll")
    file(GLOB_RECURSE built_pdb "${BINARY_DIR}/archive.pdb")
    if(MSVC)
        file(GLOB_RECURSE built_implib "${BINARY_DIR}/archive.lib")
        set(implib_name archive.lib)
    else()
        file(GLOB_RECURSE built_implib "${BINARY_DIR}/libarchive.dll.a")
        set(implib_name libarchive.dll.a)
    endif()
    if(NOT built_dll OR NOT built_implib)
        message(FATAL_ERROR "libarchive did not produce archive.dll and ${implib_name}")
    endif()
    list(GET built_dll 0 built_dll)
    list(GET built_implib 0 built_implib)
    file(COPY_FILE "${built_dll}" "${ARCHIVE_INSTALL_DIR}/bin/archive.dll")
    file(COPY_FILE "${built_implib}" "${ARCHIVE_INSTALL_DIR}/lib/${implib_name}")
    if(built_pdb)
        list(GET built_pdb 0 built_pdb)
        file(COPY_FILE "${built_pdb}" "${ARCHIVE_INSTALL_DIR}/bin/archive.pdb")
    endif()
    file(STRINGS "${BINARY_DIR}/CMakeCache.txt" source_line REGEX "^libarchive_SOURCE_DIR:STATIC=")
    string(REGEX REPLACE "^libarchive_SOURCE_DIR:STATIC=" "" source_dir "${source_line}")
    foreach(header IN ITEMS archive.h archive_entry.h)
        file(COPY_FILE "${source_dir}/libarchive/${header}" "${ARCHIVE_INSTALL_DIR}/include/${header}")
    endforeach()
else()
    message(FATAL_ERROR "Unknown PHASE: ${PHASE}")
endif()
