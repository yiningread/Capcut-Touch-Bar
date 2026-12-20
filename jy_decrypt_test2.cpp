#include <dlfcn.h>
#include <stdio.h>
#include <fstream>
#include <string>
#include <vector>
#include <iostream>

// ARM64 / libc++ : std::string return via hidden pointer as first arg for non-trivial returns
using EnableFn = void (*)(void*, bool);
using Decrypt3Fn = void (*)(std::string* ret, void* thiz, const std::string& data, const std::string& param, bool& ok);
using DecryptFileBytesFn = void (*)(void* thiz, const char* path, const char* param, std::vector<unsigned char>& out);
using MaybeEncFn = bool (*)(void* thiz, const std::string_view& s);

int main(int argc, char** argv) {
  if (argc < 3) return 1;
  void* h = dlopen(argv[1], RTLD_NOW);
  if (!h) { fprintf(stderr, "dlopen %s\n", dlerror()); return 2; }
  auto enable = (EnableFn)dlsym(h, "_ZN4lvve12EncryptUtils6enableEb");
  auto dec3 = (Decrypt3Fn)dlsym(h, "_ZN4lvve12EncryptUtils7decryptERKNSt3__112basic_stringIcNS1_11char_traitsIcEENS1_9allocatorIcEEEES9_Rb");
  auto decBytes = (DecryptFileBytesFn)dlsym(h, "_ZN4lvve12EncryptUtils16decryptFileBytesEPKcS2_RNSt3__16vectorIhNS3_9allocatorIhEEEE");
  fprintf(stderr, "enable=%p dec3=%p decBytes=%p\n", (void*)enable, (void*)dec3, (void*)decBytes);
  enable(nullptr, true);

  std::ifstream in(argv[2], std::ios::binary);
  std::string cipher((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
  fprintf(stderr, "cipher bytes=%zu head=%.40s\n", cipher.size(), cipher.c_str());

  if (decBytes) {
    std::vector<unsigned char> out;
    decBytes(nullptr, argv[2], "{}", out);
    fprintf(stderr, "decBytes size=%zu\n", out.size());
    if (!out.empty()) {
      fwrite(out.data(), 1, std::min(out.size(), (size_t)500), stdout);
      printf("\n");
      if (argc >= 4) {
        FILE* f = fopen(argv[3], "wb");
        fwrite(out.data(), 1, out.size(), f);
        fclose(f);
      }
      return 0;
    }
    out.clear();
    decBytes(nullptr, argv[2], "", out);
    fprintf(stderr, "decBytes empty-param size=%zu\n", out.size());
    if (!out.empty()) {
      fwrite(out.data(), 1, std::min(out.size(), (size_t)500), stdout);
      printf("\n");
      return 0;
    }
  }

  if (dec3) {
    bool ok = false;
    std::string ret;
    dec3(&ret, nullptr, cipher, std::string("{}"), ok);
    fprintf(stderr, "dec3 ok=%d size=%zu\n", ok, ret.size());
    if (!ret.empty()) {
      fwrite(ret.data(), 1, std::min(ret.size(), (size_t)500), stdout);
      printf("\n");
      return 0;
    }
    ok = false; ret.clear();
    dec3(&ret, nullptr, cipher, std::string(""), ok);
    fprintf(stderr, "dec3 empty ok=%d size=%zu\n", ok, ret.size());
    if (!ret.empty()) {
      fwrite(ret.data(), 1, std::min(ret.size(), (size_t)500), stdout);
      printf("\n");
    }
  }
  return 0;
}
