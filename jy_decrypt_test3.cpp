#include <dlfcn.h>
#include <fstream>
#include <iostream>
#include <string>
int main(int argc, char** argv) {
  void* h = dlopen(argv[1], RTLD_NOW);
  if (!h) { std::cerr << dlerror() << "\n"; return 2; }
  using EnableFn = void(*)(void*, bool);
  using DecryptFn = std::string(*)(void*, const std::string&, const std::string&, bool&);
  auto enable = (EnableFn)dlsym(h, "_ZN4lvve12EncryptUtils6enableEb");
  auto decrypt = (DecryptFn)dlsym(h, "_ZN4lvve12EncryptUtils7decryptERKNSt3__112basic_stringIcNS1_11char_traitsIcEENS1_9allocatorIcEEEES9_Rb");
  std::cerr << "enable=" << (void*)enable << " decrypt=" << (void*)decrypt << "\n";
  std::ifstream in(argv[2], std::ios::binary);
  std::string cipher((std::istreambuf_iterator<char>(in)), {});
  enable(nullptr, true);
  bool ok=false;
  std::string out = decrypt(nullptr, cipher, std::string("{}"), ok);
  std::cerr << "ok=" << ok << " size=" << out.size() << " head=" << out.substr(0, 80) << "\n";
  if (out.size() && out[0]=='{') {
    std::ofstream(argv[3], std::ios::binary).write(out.data(), out.size());
    return 0;
  }
  return 1;
}
