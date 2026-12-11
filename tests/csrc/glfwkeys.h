// glfwkeys.h: GLFW's header as the tests read it, for its key and button tokens (tests/src/keys.kama) and its window
// (hooks.c). With GLFW_INCLUDE_NONE, so no OpenGL header comes with it: the tests draw nothing, and a Linux machine
// building them has no reason to have one (tools/check-glfw.sh holds it). kama emits each extern header into one shared
// header, which every unit of the program includes.
#ifndef WINDOWTESTS_GLFWKEYS_H
#define WINDOWTESTS_GLFWKEYS_H

#ifndef __EMSCRIPTEN__
#define GLFW_INCLUDE_NONE
#include <GLFW/glfw3.h>
#endif

#endif
