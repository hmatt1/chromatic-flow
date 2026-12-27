# LÖVE 12 for the browser, from the same source as the app: what LÖVE's megasource does for Windows, but
# only with what Chromatic Flow needs. Started by build.py, which also puts love.patch on LÖVE.
#   MEGA   a checkout of love2d/megasource        LOVE   a checkout of love2d/love
cmake_minimum_required(VERSION 3.19)
project(chromatic-flow-web C CXX)
set(CMAKE_POLICY_VERSION_MINIMUM 3.5)

# Exceptions of the browser's own, for C++ and for Lua's errors: those made in JavaScript are slow
add_compile_options(-fwasm-exceptions -sSUPPORT_LONGJMP=wasm)
add_link_options(-fwasm-exceptions -sSUPPORT_LONGJMP=wasm)

# One file in the end: nothing is shared, or has to run at any address
set_property(GLOBAL PROPERTY TARGET_SUPPORTS_SHARED_LIBS FALSE)
set(CMAKE_C_COMPILE_OPTIONS_PIC "")
set(CMAKE_CXX_COMPILE_OPTIONS_PIC "")

set(LIBS ${MEGA}/libs)
set(SKIP_INSTALL_ALL TRUE)
set(MEGA TRUE)
set(LOVE_JIT OFF CACHE BOOL "" FORCE)

# Only the interpreter is worth making faster at the cost of its size
file(GLOB LUA ${LIBS}/lua-5.1.5/src/*.c)
list(FILTER LUA EXCLUDE REGEX "/(lua|luac|print)\\.c$")
add_library(lua51 STATIC ${LUA})
target_include_directories(lua51 PUBLIC ${LIBS}/lua-5.1.5/src)
target_compile_options(lua51 PRIVATE -O3)
set(MEGA_LUA51 lua51)

file(GLOB ZLIB ${LIBS}/zlib-1.3.1/*.c)
add_library(zlibstatic STATIC ${ZLIB})
configure_file(${LIBS}/zlib-1.3.1/zconf.h.in zlib/zconf.h COPYONLY)
target_include_directories(zlibstatic PUBLIC ${LIBS}/zlib-1.3.1 ${CMAKE_BINARY_DIR}/zlib)
target_compile_definitions(zlibstatic PRIVATE HAVE_UNISTD_H)
set(MEGA_ZLIB zlibstatic)
set(FT_DISABLE_ZLIB ON CACHE BOOL "" FORCE)
foreach(OTHER BZIP2 PNG HARFBUZZ BROTLI)
	set(FT_DISABLE_${OTHER} ON CACHE BOOL "" FORCE)
endforeach()
add_subdirectory(${LIBS}/freetype freetype EXCLUDE_FROM_ALL)
set(MEGA_FREETYPE freetype)
add_subdirectory(${LIBS}/harfbuzz harfbuzz EXCLUDE_FROM_ALL)
set(MEGA_HARFBUZZ harfbuzz)

set(OGG_LIBRARY ogg-static)
add_subdirectory(${LIBS}/libogg-1.3.2 ogg EXCLUDE_FROM_ALL)
target_include_directories(ogg-static PUBLIC ${LIBS}/libogg-1.3.2/android)          # a config_types.h that fits
add_subdirectory(${LIBS}/libvorbis-1.3.5 vorbis EXCLUDE_FROM_ALL)
add_subdirectory(${LIBS}/libtheora-1.1.1 theora EXCLUDE_FROM_ALL)
set(MEGA_LIBOGG ogg-static)
set(MEGA_LIBVORBIS vorbis-static)
set(MEGA_LIBVORBISFILE vorbisfile-static)
set(MEGA_LIBTHEORA theora-static)

set(SDL_SHARED OFF CACHE BOOL "" FORCE)
set(SDL_STATIC ON CACHE BOOL "" FORCE)
set(SDL_TEST_LIBRARY OFF CACHE BOOL "" FORCE)
foreach(PART AUDIO CAMERA GPU HAPTIC HIDAPI JOYSTICK POWER RENDER SENSOR VULKAN)
	set(SDL_${PART} OFF CACHE BOOL "" FORCE)
endforeach()
add_subdirectory(${LIBS}/SDL3 SDL3 EXCLUDE_FROM_ALL)
set(MEGA_SDL3 SDL3-static)
# Emscripten has an OpenAL of its own, on Web Audio
set(MEGA_OPENAL "")
include_directories(SYSTEM ${EMSCRIPTEN_ROOT_PATH}/cache/sysroot/include/AL)

add_compile_options("$<$<COMPILE_LANGUAGE:CXX>:SHELL:-include new>")          # which LÖVE takes for granted
add_subdirectory(${LOVE} love)
# What a browser can't have
foreach(LIST LINK_LIBRARIES INTERFACE_LINK_LIBRARIES)
	get_target_property(LINKED liblove ${LIST})
	list(REMOVE_ITEM LINKED love_3p_enet love_3p_luahttps love_3p_luasocket love_physics love_3p_box2d)
	set_property(TARGET liblove PROPERTY ${LIST} ${LINKED})
endforeach()
set_target_properties(love_graphics PROPERTIES INTERFACE_LINK_LIBRARIES "love_graphics_root;love_graphics_opengl")
target_link_options(love PRIVATE
	-O3 -lopenal -sMIN_WEBGL_VERSION=2 -sMAX_WEBGL_VERSION=2
	-sALLOW_MEMORY_GROWTH -sINITIAL_MEMORY=64MB -sSTACK_SIZE=1MB
	-sMODULARIZE -sEXPORT_NAME=Love -sENVIRONMENT=web -sFORCE_FILESYSTEM
	-sEXPORTED_RUNTIME_METHODS=FS
	-sINCOMING_MODULE_JS_API=arguments,canvas,instantiateWasm,onAbort,postMainLoop,preRun)
# Less to load
target_compile_definitions(love_3p_physfs PRIVATE PHYSFS_SUPPORTS_DEFAULT=0 PHYSFS_SUPPORTS_ZIP=1)
target_compile_definitions(SDL3-static PRIVATE SDL_LEAN_AND_MEAN=1)
target_compile_definitions(harfbuzz PRIVATE HB_LEAN)
foreach(LIB freetype harfbuzz zlibstatic lua51 ogg-static vorbis-static vorbisfile-static theora-static)
	target_compile_options(${LIB} PRIVATE -w)
endforeach()
