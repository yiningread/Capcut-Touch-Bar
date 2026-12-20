#include <unistd.h>
#include <dlfcn.h>
#include <fstream>
#include <iostream>
#include <string>
#include <vector>
#include <cstdlib>
#include <cstring>

static std::string b64decode(const std::string& in) {
  static const std::string tbl="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  std::string out; out.reserve(in.size()*3/4);
  int val=0, valb=-8;
  for (unsigned char c: in) {
    if (c=='='||c=='\n'||c=='\r') continue;
    size_t p=tbl.find(c); if (p==std::string::npos) continue;
    val=(val<<6)+ (int)p; valb+=6;
    if (valb>=0) { out.push_back(char((val>>valb)&0xFF)); valb-=8; }
  }
  return out;
}

int main(int argc, char** argv) {
  void* h=dlopen(argv[1], RTLD_NOW);
  using EnableFn=void(*)(void*,bool);
  using DecryptFn=std::string(*)(void*, const std::string&, const std::string&, bool&);
  using Decrypt2Fn=std::string(*)(void*, const std::string&, const std::string&);
  using DecryptFileFn=void(*)(void*, const char*, const char*, const char*);
  using IsEncFn=bool(*)(void*, const char*);
  auto enable=(EnableFn)dlsym(h,"_ZN4lvve12EncryptUtils6enableEb");
  auto decrypt=(DecryptFn)dlsym(h,"_ZN4lvve12EncryptUtils7decryptERKNSt3__112basic_stringIcNS1_11char_traitsIcEENS1_9allocatorIcEEEES9_Rb");
  auto decrypt2=(Decrypt2Fn)dlsym(h,"_ZN4lvve12EncryptUtils7decryptERKNSt3__112basic_stringIcNS1_11char_traitsIcEENS1_9allocatorIcEEEES9_");
  auto decFile=(DecryptFileFn)dlsym(h,"_ZN4lvve12EncryptUtils11decryptFileEPKcS2_S2_");
  auto isEnc=(IsEncFn)dlsym(h,"_ZN4lvve12EncryptUtils15isFileEncryptedEPKc");
  std::ifstream in(argv[2], std::ios::binary);
  std::string cipher((std::istreambuf_iterator<char>(in)),{});
  std::cerr<<"cipher="<<cipher.size()<<" isEnc="<<(isEnc?isEnc(nullptr,argv[2]):-1)<<"\n";
  enable(nullptr,true);

  // A: raw string
  bool ok=false;
  std::string out=decrypt(nullptr,cipher,std::string("{}"),ok);
  std::cerr<<"A ok="<<ok<<" size="<<out.size()<<"\n";

  // B: base64 decoded
  std::string raw=b64decode(cipher);
  std::cerr<<"b64raw="<<raw.size()<<"\n";
  ok=false; out=decrypt(nullptr,raw,std::string("{}"),ok);
  std::cerr<<"B ok="<<ok<<" size="<<out.size()<<" head="<<out.substr(0,60)<<"\n";

  // C: decrypt2
  out=decrypt2(nullptr,cipher,std::string("{}"));
  std::cerr<<"C size="<<out.size()<<" head="<<out.substr(0,60)<<"\n";
  out=decrypt2(nullptr,raw,std::string("{}"));
  std::cerr<<"D size="<<out.size()<<" head="<<out.substr(0,60)<<"\n";

  // E: decryptFile
  const char* outp=argv[3];
  unlink(outp);
  decFile(nullptr, argv[2], "{}", outp);
  std::ifstream check(outp, std::ios::binary);
  std::string fileout((std::istreambuf_iterator<char>(check)),{});
  std::cerr<<"E file size="<<fileout.size()<<" head="<<fileout.substr(0,60)<<"\n";
  return 0;
}
