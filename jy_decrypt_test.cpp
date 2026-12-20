#include <dlfcn.h>
#include <stdio.h>
#include <string>
typedef void (*EnableFn)(void*, bool);
typedef int (*DecryptFileFn)(void*, const char*, const char*, const char*); // unknown return
// Actually member function: decryptFile(this, in, param, out) — this can be null
typedef void (*DecryptFileFn2)(void* thiz, const char* in, const char* param, const char* out);

int main(int argc, char** argv) {
  if (argc < 4) return 1;
  void* h = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL);
  if (!h) { fprintf(stderr, "dlopen: %s\n", dlerror()); return 2; }
  auto enable = (EnableFn)dlsym(h, "_ZN4lvve12EncryptUtils6enableEb");
  auto dec = (DecryptFileFn2)dlsym(h, "_ZN4lvve12EncryptUtils11decryptFileEPKcS2_S2_");
  fprintf(stderr, "enable=%p dec=%p\n", enable, dec);
  if (!enable || !dec) return 3;
  enable(nullptr, true);
  dec(nullptr, argv[2], "{}", argv[3]);
  fprintf(stderr, "done\n");
  return 0;
}
