cmake_minimum_required(VERSION 3.24)
project(archive_external LANGUAGES C)
include(ExternalProject)
include(ProcessorCount)

if(CMAKE_CONFIGURATION_TYPES)
    message(FATAL_ERROR "Use a single-configuration generator and separate build directories")
endif()
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Release CACHE STRING "archive configuration" FORCE)
endif()
if(NOT CMAKE_BUILD_TYPE MATCHES "^(Debug|Release|RelWithDebInfo|MinSizeRel)$")
    message(FATAL_ERROR "Unsupported CMAKE_BUILD_TYPE: ${CMAKE_BUILD_TYPE}")
endif()

set(ARCHIVE_VERSION "3.8.11" CACHE STRING "Pinned libarchive release")
set(ARCHIVE_SHA256 "" CACHE STRING "SHA256 for a custom release")
set(ARCHIVE_URL "" CACHE STRING "Optional archive URL or local file")
set(ARCHIVE_SOURCE_DIR "" CACHE PATH "Optional existing unmodified sources")
set(ARCHIVE_INSTALL_DIR "${CMAKE_CURRENT_BINARY_DIR}/install" CACHE PATH "Installed archive SDK")

ProcessorCount(default_jobs)
if(NOT default_jobs)
    set(default_jobs 4)
endif()
set(ARCHIVE_JOBS "${default_jobs}" CACHE STRING "Parallel build jobs")
if(NOT ARCHIVE_JOBS MATCHES "^[1-9][0-9]*$")
    message(FATAL_ERROR "ARCHIVE_JOBS must be positive")
endif()

get_filename_component(ARCHIVE_INSTALL_DIR "${ARCHIVE_INSTALL_DIR}" ABSOLUTE)

set(hash_3.8.11 a3dc0872b1b39da34dc18ef1b944f0f11ffd37425d70ae04be679279f1cf43d2)
if(ARCHIVE_SHA256)
    set(archive_hash "${ARCHIVE_SHA256}")
else()
    set(archive_hash "${hash_${ARCHIVE_VERSION}}")
endif()
if(NOT archive_hash AND NOT ARCHIVE_SOURCE_DIR)
    message(FATAL_ERROR "Supply ARCHIVE_SHA256 for unlisted releases")
endif()

get_filename_component(default_external_root
    "${CMAKE_CURRENT_SOURCE_DIR}/../../../../operating_system/external_build" ABSOLUTE)
set(EXTERNAL_BUILD_ROOT "${default_external_root}" CACHE PATH "Shared external_build root")
get_filename_component(EXTERNAL_BUILD_ROOT "${EXTERNAL_BUILD_ROOT}" ABSOLUTE)

if(NOT ARCHIVE_URL)
    set(ARCHIVE_URL "https://github.com/libarchive/libarchive/releases/download/v${ARCHIVE_VERSION}/libarchive-${ARCHIVE_VERSION}.tar.xz")
endif()

if(CMAKE_SYSTEM_NAME STREQUAL "Darwin")
    include(macos.cmake)
    return()
endif()

if(NOT WIN32)
    message(FATAL_ERROR "Supported platforms are Windows and macOS")
endif()
option(__REACTOS__ "Target Windows XP/ReactOS" OFF)
if(__REACTOS__)
    if(NOT MINGW OR NOT CMAKE_SIZEOF_VOID_P EQUAL 4)
        message(FATAL_ERROR "XP requires 32-bit MinGW targeting MSVCRT, without UCRT")
    endif()
    include(CheckCSourceCompiles)
    check_c_source_compiles("#include <_mingw.h>\n#ifdef _UCRT\n#error UCRT is unavailable on XP\n#endif\nint main(void) { return 0; }" ARCHIVE_XP_MSVCRT_TOOLCHAIN)
    if(NOT ARCHIVE_XP_MSVCRT_TOOLCHAIN)
        message(FATAL_ERROR "The XP toolchain must use MSVCRT, not UCRT")
    endif()
    set(profile xp)
else()
    if(NOT MSVC AND NOT MINGW)
        message(FATAL_ERROR "Supported Windows compilers: MSVC and MinGW")
    endif()
    set(profile windows)
endif()

if(CMAKE_C_COMPILER_ARCHITECTURE_ID STREQUAL "ARM64")
    set(target_arch arm64)
elseif(CMAKE_SIZEOF_VOID_P EQUAL 8)
    set(target_arch x64)
else()
    set(target_arch Win32)
endif()

if(MSVC)
    set(toolchain_name msvc)
else()
    set(toolchain_name mingw)
endif()

if(DEFINED EXTERNAL_BUILD_HEADER_STORAGE_ROOT)
    set(storage_root "${EXTERNAL_BUILD_HEADER_STORAGE_ROOT}")
else()
    get_filename_component(storage_root
        "${CMAKE_CURRENT_SOURCE_DIR}/../../../../operating_system/storage-windows" ABSOLUTE)
endif()
# zlib and bzip2 are consumed from storage (port/base/zlib, port/base/bzip2) when present.
set(ARCHIVE_DEPENDENCY_DIR "${storage_root}/${target_arch}/${CMAKE_BUILD_TYPE}")

set(build_root "${EXTERNAL_BUILD_ROOT}/.build/archive/${toolchain_name}/${target_arch}/${CMAKE_BUILD_TYPE}")
set(settings "${CMAKE_CURRENT_BINARY_DIR}/archive-settings.cmake")
set(settings_content "# Generated archive settings\n")
foreach(name IN ITEMS CMAKE_C_COMPILER CMAKE_RC_COMPILER CMAKE_MAKE_PROGRAM
        CMAKE_SIZEOF_VOID_P CMAKE_C_COMPILER_ARCHITECTURE_ID CMAKE_BUILD_TYPE
        MSVC MINGW __REACTOS__ ARCHIVE_VERSION ARCHIVE_INSTALL_DIR ARCHIVE_JOBS ARCHIVE_DEPENDENCY_DIR)
    string(APPEND settings_content "set(${name} [==[${${name}}]==])\n")
endforeach()
file(CONFIGURE OUTPUT "${settings}" CONTENT "${settings_content}" @ONLY)

if(ARCHIVE_SOURCE_DIR)
    if(NOT EXISTS "${ARCHIVE_SOURCE_DIR}/CMakeLists.txt" OR NOT EXISTS "${ARCHIVE_SOURCE_DIR}/libarchive/archive.h")
        message(FATAL_ERROR "ARCHIVE_SOURCE_DIR must contain archive sources")
    endif()
    set(source_arguments SOURCE_DIR "${ARCHIVE_SOURCE_DIR}" DOWNLOAD_COMMAND "")
else()
    set(source_arguments
        SOURCE_DIR "${EXTERNAL_BUILD_ROOT}/archive"
        DOWNLOAD_DIR "${EXTERNAL_BUILD_ROOT}/.downloads/archive"
        URL "${ARCHIVE_URL}"
        URL_HASH "SHA256=${archive_hash}"
        DOWNLOAD_EXTRACT_TIMESTAMP TRUE)
endif()

file(MAKE_DIRECTORY "${ARCHIVE_INSTALL_DIR}/include")
if(MSVC)
    set(implib "${ARCHIVE_INSTALL_DIR}/lib/archive.lib")
else()
    set(implib "${ARCHIVE_INSTALL_DIR}/lib/libarchive.dll.a")
endif()
set(dll "${ARCHIVE_INSTALL_DIR}/bin/archive.dll")

add_library(archive SHARED IMPORTED GLOBAL)
set_target_properties(archive PROPERTIES
    IMPORTED_IMPLIB "${implib}"
    IMPORTED_LOCATION "${dll}"
    INTERFACE_INCLUDE_DIRECTORIES "${ARCHIVE_INSTALL_DIR}/include"
    IMPORTED_NO_SYSTEM TRUE)
add_library(LibArchive::LibArchive ALIAS archive)

ExternalProject_Add(archive_build ${source_arguments}
    PREFIX "${build_root}"
    BINARY_DIR "${build_root}/build"
    CONFIGURE_COMMAND "${CMAKE_COMMAND}" "-DSETTINGS_FILE=${settings}"
        "-DSOURCE_DIR=<SOURCE_DIR>" "-DBINARY_DIR=<BINARY_DIR>" -DPHASE=configure
        -P "${CMAKE_CURRENT_SOURCE_DIR}/configure.cmake"
    BUILD_COMMAND "${CMAKE_COMMAND}" "-DSETTINGS_FILE=${settings}"
        "-DBINARY_DIR=<BINARY_DIR>" -DPHASE=build
        -P "${CMAKE_CURRENT_SOURCE_DIR}/configure.cmake"
    INSTALL_COMMAND "${CMAKE_COMMAND}" "-DSETTINGS_FILE=${settings}"
        "-DBINARY_DIR=<BINARY_DIR>" -DPHASE=install
        -P "${CMAKE_CURRENT_SOURCE_DIR}/configure.cmake"
    BUILD_BYPRODUCTS "${implib}" "${dll}"
    LOG_DOWNLOAD ON LOG_CONFIGURE ON LOG_BUILD ON LOG_INSTALL ON LOG_OUTPUT_ON_FAILURE ON)

ExternalProject_Add_StepDependencies(archive_build configure "${settings}"
    "${CMAKE_CURRENT_SOURCE_DIR}/configure.cmake")

ExternalProject_Add_Step(archive_build stage_outputs
    COMMAND "${CMAKE_COMMAND}"
        "-DSDK_DIR=${ARCHIVE_INSTALL_DIR}"
        "-DSTORAGE_PROFILE_DIR=${storage_root}/${target_arch}/${CMAKE_BUILD_TYPE}"
        "-DMSVC=${MSVC}"
        -P "${CMAKE_CURRENT_SOURCE_DIR}/stage-outputs.cmake"
    DEPENDEES install
    ALWAYS TRUE
    COMMENT "Staging archive outputs into ${storage_root}/${target_arch}/${CMAKE_BUILD_TYPE}")

add_dependencies(archive archive_build)
message(STATUS "archive ${ARCHIVE_VERSION}: ${profile}, ${target_arch}, ${CMAKE_BUILD_TYPE}, install=${ARCHIVE_INSTALL_DIR}")
