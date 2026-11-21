#pragma once
#include <algorithm>
#include <cstddef>
#include <string>
#include <string_view>

namespace telexmini {
// Plan a minimal suffix rewrite of text TelexMini itself has already committed.
// The deletion length is Unicode code points, not UTF-8 bytes.
struct DirectEdit {
  unsigned deleteCount = 0;
  std::string insert;
};
inline std::size_t utf8Next(std::string_view s, std::size_t at) {
  if (at >= s.size()) return at;
  const unsigned char c = static_cast<unsigned char>(s[at]);
  const std::size_t size = c < 0x80 ? 1 :
    (c & 0xE0) == 0xC0 ? 2 : (c & 0xF0) == 0xE0 ? 3 :
    (c & 0xF8) == 0xF0 ? 4 : 1;
  return std::min(s.size(), at + size);
}
inline unsigned codepoints(std::string_view s) {
  unsigned count = 0;
  for (std::size_t i = 0; i < s.size(); i = utf8Next(s, i)) ++count;
  return count;
}
inline DirectEdit directEdit(std::string_view previous, std::string_view next) {
  std::size_t p = 0, n = 0;
  while (p < previous.size() && n < next.size()) {
    const std::size_t pe = utf8Next(previous, p);
    const std::size_t ne = utf8Next(next, n);
    if (previous.substr(p, pe - p) != next.substr(n, ne - n)) break;
    p = pe;
    n = ne;
  }
  return {codepoints(previous.substr(p)), std::string(next.substr(n))};
}
}  // namespace telexmini
