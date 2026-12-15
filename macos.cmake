if(NOT CMAKE_OSX_ARCHITECTURES MATCHES "^(arm64|x86_64|arm64;x86_64)$")
    message(FATAL_ERROR "Set CMAKE_OSX_ARCHITECTURES to arm64, x86_64, or arm64;x86_64")
endif()
include("${CMAKE_CURRENT_LIST_DIR}/../cmake/ExternalPort.cmake")
external_port_source(archive "${ARCHIVE_SOURCE_DIR}" "${ARCHIVE_URL}" "${archive_hash}" source_dir)

set(library_dir "${CMAKE_CURRENT_BINARY_DIR}/library")
set(dylib "${library_dir}/libarchive.dylib")
set(override_file "${CMAKE_CURRENT_BINARY_DIR}/archive-install-name.cmake")
file(CONFIGURE OUTPUT "${override_file}" CONTENT [=[
function(set_archive_install_name)
    set_property(TARGET archive PROPERTY VERSION)
    set_property(TARGET archive PROPERTY SOVERSION)
    set_target_properties(archive PROPERTIES
        INSTALL_NAME_DIR "@rpath"
        BUILD_WITH_INSTALL_NAME_DIR TRUE)
endfunction()
cmake_language(DEFER CALL set_archive_install_name)
]=] @ONLY)

string(REPLACE ";" "|" upstream_architectures "${CMAKE_OSX_ARCHITECTURES}")

ExternalProject_Add(archive_build
    LIST_SEPARATOR "|"
    SOURCE_DIR "${source_dir}"
    DOWNLOAD_COMMAND ""
    CMAKE_ARGS
        "-DCMAKE_BUILD_TYPE=${CMAKE_BUILD_TYPE}"
        "-DCMAKE_OSX_ARCHITECTURES=${upstream_architectures}"
        "-DCMAKE_OSX_DEPLOYMENT_TARGET=${CMAKE_OSX_DEPLOYMENT_TARGET}"
        "-DCMAKE_OSX_SYSROOT=${CMAKE_OSX_SYSROOT}"
        "-DCMAKE_C_COMPILER=${CMAKE_C_COMPILER}"
        "-DCMAKE_LIBRARY_OUTPUT_DIRECTORY=${library_dir}"
        "-DCMAKE_PROJECT_libarchive_INCLUDE=${override_file}"
        -DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=ONLY
        -DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=ONLY
        -DBUILD_SHARED_LIBS=ON
        -DENABLE_TEST=OFF -DENABLE_WERROR=OFF
        -DENABLE_TAR=OFF -DENABLE_CPIO=OFF -DENABLE_CAT=OFF -DENABLE_UNZIP=OFF
        -DENABLE_OPENSSL=OFF -DENABLE_MBEDTLS=OFF -DENABLE_NETTLE=OFF
        -DENABLE_LIBB2=OFF -DENABLE_LZ4=OFF -DENABLE_LZO=OFF -DENABLE_ZSTD=OFF
        -DENABLE_EXPAT=OFF -DENABLE_PCREPOSIX=OFF -DENABLE_PCRE2POSIX=OFF
    BUILD_COMMAND "${CMAKE_COMMAND}" --build <BINARY_DIR> --target archive --parallel "${ARCHIVE_JOBS}"
    BUILD_BYPRODUCTS "${dylib}"
    INSTALL_COMMAND ""
    LOG_CONFIGURE ON LOG_BUILD ON LOG_OUTPUT_ON_FAILURE ON)

ExternalProject_Add_StepDependencies(archive_build configure "${override_file}")

if(PORT_MACOS_CODE_SIGN_IDENTITY)
    ExternalProject_Add_Step(archive_build codesign
        COMMAND /usr/bin/codesign --force --sign "${PORT_MACOS_CODE_SIGN_IDENTITY}" "${dylib}"
        DEPENDEES build
        DEPENDERS install
        ALWAYS TRUE
        COMMENT "Code signing ${dylib}")
endif()

foreach(directory IN ITEMS binary library)
    install(FILES "${dylib}" DESTINATION "${directory}")
endforeach()
install(FILES "${source_dir}/libarchive/archive.h" "${source_dir}/libarchive/archive_entry.h"
    DESTINATION include)
