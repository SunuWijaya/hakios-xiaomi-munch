// SPDX-License-Identifier: GPL-3.0-or-later
//
// FairPlay import/forget query and JSON helpers for munch_anisetted.
// Part of the FairPlay integration ported from tiann/iDroid PR #4065 via the
// AppleID fork (see userland/src/fpdec/LICENSE).
// Never log credential bodies or selectors.

#ifndef MUNCH_FAIRPLAY_API_H
#define MUNCH_FAIRPLAY_API_H

#include <cctype>
#include <cstddef>
#include <string>

static inline int
fairplay_hex_digit(char c)
{
	if (c >= '0' && c <= '9') return c - '0';
	if (c >= 'a' && c <= 'f') return c - 'a' + 10;
	if (c >= 'A' && c <= 'F') return c - 'A' + 10;
	return -1;
}

/* Extract a URL-encoded query parameter from path. Returns false when the
 * key is absent (or the key's value has a malformed %XX escape). */
static inline bool
fairplay_query_param(const char *path, const char *key, std::string &out)
{
	out.clear();
	if (path == NULL || key == NULL || key[0] == '\0') return false;
	const char *q = path;
	while (*q != '\0' && *q != '?') q++;
	if (*q != '?') return false;
	q++;

	size_t klen = 0u;
	while (key[klen] != '\0') klen++;

	while (*q != '\0') {
		const char *amp = q;
		while (*amp != '\0' && *amp != '&') amp++;
		size_t plen = (size_t)(amp - q);
		bool match = plen > klen && q[klen] == '=';
		if (match) {
			for (size_t i = 0u; i < klen; i++) {
				if (q[i] != key[i]) {
					match = false;
					break;
				}
			}
		}
		if (match) {
			std::string decoded;
			decoded.reserve(plen - klen - 1u);
			for (size_t i = klen + 1u; i < plen; i++) {
				char c = q[i];
				if (c == '%') {
					if (i + 2u >= plen) return false;
					int hi = fairplay_hex_digit(q[i + 1u]);
					int lo = fairplay_hex_digit(q[i + 2u]);
					if (hi < 0 || lo < 0) return false;
					c = (char)((hi << 4) | lo);
					i += 2u;
				}
				decoded.push_back(c);
			}
			out.swap(decoded);
			return true;
		}
		if (*amp == '\0') break;
		q = amp + 1;
	}
	return false;
}

/* False only when the query explicitly requests scan=0. */
static inline bool
fairplay_scan_requested(const char *path)
{
	std::string scan;
	if (!fairplay_query_param(path, "scan", scan)) return true;
	return scan != "0";
}

static inline std::string
fairplay_wrap_import(const std::string &import_json, const std::string &scan_json, bool include_scan)
{
	std::string out;
	out.reserve(import_json.size() + (include_scan ? scan_json.size() + 10u : 0u) + 14u);
	out += "{\"import\":";
	out += import_json;
	if (include_scan) {
		out += ",\"scan\":";
		out += scan_json;
	}
	out += "}";
	return out;
}

#endif /* MUNCH_FAIRPLAY_API_H */
