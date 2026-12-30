# Blood 0.0.25 library experiments

30 December 2026 · [Design consequences](architecture.md) · [Package inventory](blood.md)

**Result:** keep a single URL adapter. Normal parsing and resolution matched every selected
row, but internationalized hostnames exposed a separate gap. All 207 mismatches were inputs
accepted where the expected result was rejection. This blocks using the library unchanged
as the browser's authority for network destinations.

## Scope and inputs

The original library experiments ran in a disposable workspace. No browser, JS engine or
WPT harness ran. The experiments used the native development build
of Blood 0.0.25, its shipped standard library and two unmodified package directories from
[the matching release][blood]. A `probe` executable with `caps: [.Stdio]` depended on the
`html` and `graph` members with `caps: []`. It read projected JSON from stdin, reporting
row numbers and counts. The offline run repeated with identical URL and entity results.
The repository now includes an optional Blood runner for the five URL datasets.
[Offline tests](../tools/refs/library_tests.blood) also repeat the UTF-16, SlotMap, BigInt
and floating-point checks with the installed standard library. The `html` and `graph`
package results remain observations from the original workspace.

URL inputs: [WPT commit `268d47fe`][wpt]. Keep zero-based indices in the original JSON arrays,
including comment positions. The test identity is `(revision, filename, index, comparison)`.
Skip string comments; follow the upstream filter for the empty IDNA input. No other rows
were removed. All URL fields below were compared as exact strings.

| Resource | Rows run | Expected success, matched | Expected rejection, matched | Unexpected acceptance |
|---|---:|---:|---:|---:|
| `urltestdata.json` | 987 | 682/682 | 305/305 | 0 |
| `urltestdata-javascript-only.json` | 3 | 3/3 | 0/0 | 0 |
| `IdnaTestV2.json` | 2,675 | 1,560/1,560 | 918/1,115 | 197 |
| `IdnaTestV2-removed.json` | 20 | 0/0 | 13/20 | 7 |
| `toascii.json` | 87 | 68/68 | 16/19 | 3 |

### How to repeat the comparison

```sh
blood --frozen run refs.main -- --fetch --only wpt
BLOOD_OFFLINE=1 nice -n 15 blood --frozen run refs.main -- --probe-url
```

Only the first command needs network access on a new checkout. The [runner](../tools/refs/url_probe.blood)
verifies the WPT checkout, then reads the JSON blobs directly from the named Git commit.
It checks row identities, required fields and coverage counts. A zero exit means the measurements
match the table, **including all 207 unexpected acceptances**. A correction, a different failing
row or a lost pass requires review. Nothing rewrites the baseline. The ordinary gate exercises
the comparator on [synthetic inputs](../tools/refs/url_probe_tests.blood) without WPT.

1. Preserve each input and non-null base as UTF-16 units. Convert with
   `std.utf16.utf16_to_utf8_lossy` at the URL's scalar-string boundary, including lone surrogates.
   This was the original experiment. The repository runner obtains the same scalar strings
   directly from `std.json`, which combines surrogate pairs and replaces lone surrogates.
   Use `std.url.parse(input)` without a base and `std.url.resolve(base, input)` otherwise.
   A `Malformed` result matches an expected parse failure. No OS resolver is involved.
2. For the two [constructor datasets][constructor] compare `href()` and the protocol,
   username, password, host, hostname, port, pathname, search and hash on every success.
   Compose the getters from the parsed fields: append `:` to scheme, append a present port
   to host, use the bare host for hostname, and prefix only nonempty query/fragment strings.
   Compare `origin()` wherever supplied (**471/471**). For the nine `searchParams` rows,
   iterate `next_param`, encode each key and value with `encode_form`, join pairs with `&`
   and compare the result (**9/9**). This does not exercise setters, DOM anchors, mutable
   search parameters, JavaScript exceptions or origin identity.
3. For [IDNA][idna], [older IDNA cases][removed] and [ToASCII][ascii], parse
   `https://` + input + `/x`. Require rejection on `output: null`. For other rows compare
   the serialized URL and its components with the expected ASCII host and `/x` path.
   Only the URL constructor behavior is in scope. The main IDNA file explicitly excludes
   bidi cases; the separate ToASCII file includes them.

The three hostname datasets matched **2,575/2,782** rows. The 207 failing rows represent 206
distinct input strings. All 197 main IDNA failures and all seven older failures contain a
zero-width joiner or non-joiner. The separate ToASCII cases include both joiner and bidi
expectations. Blood [documents omitted checks][url]. This evidence identifies a compatibility
gap; it does not establish that implementing those checks alone will finish URL support.
Keep valid internationalized labels as positive controls. Rejecting all non-ASCII input would
lose passing cases.

### Exact unexpected acceptances

Ranges are inclusive. Keep these for differential comparison. A future correction must also
preserve every currently passing row. These lists confer no permission to ship a known failure.

`IdnaTestV2.json`:

```text
16-18 29-31 162-168 177 179-182 186 304 308 312 314 334 391-394 427-430 553-554 588-593
596-597 792-795 837 844-845 935-936 1015-1018 1136-1139 1160 1163-1168 1175-1176
1189-1192 1196-1197 1230-1231 1246-1247 1389-1394 1401-1404 1420-1421 1427-1430 1475-1476
1480-1481 1513 1555-1559 1569-1571 1576-1578 1607 1619 1624-1628 1632-1634 1643-1644
1668-1669 1708-1713 1720-1721 1866-1870 1912-1915 1921-1924 1933-1935 1938 1979-1980
2030-2031 2040-2041 2048-2049 2074-2075 2123-2126 2219-2220 2241-2244 2275-2276 2292-2293
2297-2301 2308-2310 2346-2347 2351 2379-2380 2408-2412 2416-2418 2424 2616 2664
```

`IdnaTestV2-removed.json`: `7-12 18`. `toascii.json`: `25 27 76`.

## Other experiments

| Primitive | Observation | Boundary of the result |
|---|---|---|
| [HTML references][html] | For each of the 2,231 keys in [WHATWG entities.json][entities], `html.decode_entities` and `html.decode_entities_in` with `.Attribute` each returned the exact `characters` value. | Standalone spellings only. Test ambiguous suffixes, numeric errors, tokenizer states and arbitrary chunk boundaries separately. |
| [UTF-16][utf16] | All 65,536 individual code units round-tripped through WTF-8. The mixed sequence `D800 D83D DE00 DC00` also round-tripped. Lossy conversion produced `FFFD 1F600 FFFD` as scalar values. | Single units and one mixed sequence do not cover all multi-unit inputs. |
| [SlotMap][slots] | Removed a key, reused the slot and observed the old key go stale. The first insert in a second map of the same type produced the same raw key as the original. | Include owner identity. No cross-table or cross-process uniqueness guarantee. |
| [Graph][graph] | Enumerated all 512 three-vertex directed graphs, including self-edges. For all 4,608 ordered vertex pairs, `tarjan_scc().same_component` agreed with independent transitive closure plus reflexivity. | SCC equivalence only. A singleton is recursive only if it has a self-edge. This says nothing about our checker or its call extraction. |
| [BigInt][bigint] | Signed `div_rem` on −7 and 3 gave quotient −2 and remainder −1. The repository test also checks that zero as divisor returns `std.DivByZero`. | One sign and rounding check. Full BigInt semantics need Test262. |

The [floating-point routines][float] produce shortest round-trip digits with different
presentation rules from [ECMAScript number conversion][number]. The first two output columns
were measured. The final column is the target, independent of those measurements.

| Binary64 input | `push_f64_shortest` | `push_f64_shortest_compact` | JS string |
|---|---|---|---|
| Negative zero | `-0.0` | `-0` | `0` |
| 10⁻⁶ | `1e-6` | `1e-6` | `0.000001` |
| 10¹⁶ | `1e16` | `1e16` | `10000000000000000` |
| 10²¹ | `1e21` | `1e21` | `1e+21` |
| Positive infinity | `inf` | `inf` | `Infinity` |

## Source fingerprints

SHA-256 of the downloaded bytes, before projection. The WHATWG table is a living resource;
if it changes, review the delta before updating the baseline.

```text
3a3b289969b327a7801c62cc05001a441bb4b8acd64ef33c4b8b761f04640af3  urltestdata.json
a8190440b57604ea04d7fe4528617eb51ecdc7e993f9a89aaa222aad43f1fdb2  urltestdata-javascript-only.json
84de621e5239676e59e5a3e68ef3e2b1acde9da5480a633d2ef446ef03238b76  IdnaTestV2.json
921d56cc415159e36883e26eeb6f9924f399c5fbb24645a9c661aa790e3f8e94  IdnaTestV2-removed.json
644eba9d5b593df8095cfa307222f3014542ff9cc02d555f8e5660059d80470f  toascii.json
d741d877ac77c4194c4ad526b5b4a19aef8dfe411ab840a466891cdbb9f362e6  entities.json
```

[blood]: https://github.com/anomalyco/blood/tree/427981f4d5a53da52eaa1f70b75170bd23c2de46
[wpt]: https://github.com/web-platform-tests/wpt/tree/268d47fe0e5c674060fc32e088cf956d754715b0/url/resources
[constructor]: https://github.com/web-platform-tests/wpt/blob/268d47fe0e5c674060fc32e088cf956d754715b0/url/url-constructor.any.js
[idna]: https://github.com/web-platform-tests/wpt/blob/268d47fe0e5c674060fc32e088cf956d754715b0/url/IdnaTestV2.any.js
[removed]: https://github.com/web-platform-tests/wpt/blob/268d47fe0e5c674060fc32e088cf956d754715b0/url/IdnaTestV2-removed.any.js
[ascii]: https://github.com/web-platform-tests/wpt/blob/268d47fe0e5c674060fc32e088cf956d754715b0/url/toascii.window.js
[url]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/std/url.blood#L1-L23
[html]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/pkg/html/entity.blood
[entities]: https://html.spec.whatwg.org/entities.json
[utf16]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/std/utf16.blood
[slots]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/std/slot_map.blood#L17-L49
[graph]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/pkg/graph/topo_scc.blood
[bigint]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/std/bigint/arith.blood#L518-L532
[float]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/std/text/float.blood#L648-L662
[number]: https://tc39.es/ecma262/#sec-numeric-types-number-tostring
