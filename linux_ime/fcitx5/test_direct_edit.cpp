#include "direct_edit.h"
#include "c_api.h"
#include <algorithm>
#include <cstdlib>
#include <iostream>
#include <string>
#include <string_view>
#include <vector>

static std::string removeLast(std::string text, unsigned count) {
  while (count-- && !text.empty()) {
    const auto end = text.size();
    auto p = end - 1;
    while (p > 0 && (static_cast<unsigned char>(text[p]) & 0xC0) == 0x80) --p;
    text.erase(p);
  }
  return text;
}
int main(int argc, char** argv) {
  if (argc != 2) return 2;
  tm_composer* composer = tm_create(argv[1], "", "");
  if (!composer) return 2;
  unsigned tests=0, failed=0;
  auto check=[&](bool ok, std::string_view label) {
    ++tests;
    if (!ok) {
      ++failed;
      std::cerr << "FAIL " << label << "\n";
    }
  };
  for (const auto& [keys, desired] :
       std::vector<std::pair<std::string, std::string>>{
         {"tieengs","tiếng"}, {"ddang","đang"}, {"boons","bốn"},
         {"chayj","chạy"}, {"vieetj","việt"}, {"now","nơ"},
         {"as","á"}, {"room","rôm"}, {"boost","boost"},
         {"parameter","parameter"}, {"w","ư"}}) {
    tm_reset(composer);
    tm_configure(composer, 1, 0, 0, 1);
    std::string document = "safe ";
    std::string rendered;
    bool valid = true;
    for (unsigned char ch : keys) {
      const char* next = tm_push(composer, ch);
      const auto edit = telexmini::directEdit(rendered, next ? next : "");
      if (edit.deleteCount > telexmini::codepoints(rendered)) valid = false;
      document = removeLast(document, edit.deleteCount) + edit.insert;
      rendered = next ? next : "";
    }
    const char* result = tm_finish(composer);
    const std::string final = result ? result : "";
    const auto edit = telexmini::directEdit(rendered, final);
    document = removeLast(document, edit.deleteCount) + edit.insert;
    check(valid && document == "safe " + desired,
          "direct text for " + keys);
  }
  check(telexmini::directEdit("ti", "tie").deleteCount == 0, "append");
  check(telexmini::directEdit("to", "tô").deleteCount == 1, "replace ascii");
  check(telexmini::directEdit("tôi", "tối").deleteCount == 2, "replace multibyte");
  check(telexmini::codepoints("😀a") == 2, "unicode cp");
  check(telexmini::directEdit("","").deleteCount == 0, "empty");
  check(telexmini::directEdit("bốn","").deleteCount == 3, "delete own word");
  for (unsigned count=0; count<6; ++count) {
    tm_reset(composer);
    std::string screen,rendered;
    for (unsigned char ch : std::string("tieengs")) {
      tm_push(composer, ch);
      std::string next=tm_text(composer);
      auto change=telexmini::directEdit(rendered,next);
      screen=removeLast(screen,change.deleteCount)+change.insert;
      rendered=next;
    }
    tm_backspace(composer);
    const std::string after=tm_text(composer);
    auto edit=telexmini::directEdit(rendered,after);
    screen=removeLast(screen,edit.deleteCount)+edit.insert;
    check(screen==after,"backspace");
  }
  std::cout << "FCITX_DIRECT_COMMIT cases=" << tests
            << " failures=" << failed << "\n";
  tm_destroy(composer);
  return failed ? 1 : 0;
}
