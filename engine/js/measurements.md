# Interpreter measurements

Baseline: `7647bd2`. Build each revision with `blood --frozen build headless.main -o out/headless`.
Run `nice -n 15 out/headless --input out/case.html` on each input. Timings below are medians
of nine alternating process runs per revision on a shared Apple ARM64 machine. They include
startup, HTML parsing, rendering and trace generation. Small differences are noisy.

Each row below is a separate complete input. Substitute the integer size for `N`.

```html
<script>var o={};for(var i=0;i<N;i++){o['k'+i]=i;}console.log(Object.keys(o).length);</script>
<script>var a=[];for(var i=0;i<N;i++){a.push(i);}console.log(a.length);</script>
<script>var s='';for(var i=0;i<N;i++){s+='x';}console.log(s.length);</script>
<script>function fib(n){return n<2?n:fib(n-1)+fib(n-2)} console.log(fib(20));</script>
```

| Input | Sizes | Before (ms) | After (ms) |
|---|---|---|---|
| Named writes and Object.keys | 1000 / 2000 / 4000 | 10.37 / 19.54 / 66.22 | 5.39 / 7.11 / 9.86 |
| Array push | 1000 / 2000 / 4000 | 10.64 / 23.67 / 85.73 | 5.46 / 7.00 / 8.91 |
| Literal append | 250 / 500 / 1000 | 4.11 / 4.46 / 4.85 | 3.96 / 4.16 / 4.39 |
| Literal append | 4000 / 8000 / 16000 | string budget exhausted at all sizes | 6.23 / 9.11 / 13.80 |
| fib(20), result 6765 | 20 | 21.23 | 13.18 |

Profile with `blood --frozen profile headless.main --alloc --runs 1 --warmup 0 --limit 10 --`
followed by `--input out/case.html` (use limit 12 for named writes). Results cover the
whole process. At 1000 literal appends allocations fell from 10.2K / 7.2 MiB to 275 / 420.1 KiB.
At 2000 named writes allocations fell from 22.3K to 16.3K but bytes grew from 1.8 to 2.3 MiB.
The larger cell, hash tables and retained payloads cost memory. For fib(20), comparing the
intermediate build immediately before direct parameter slots to the final one, allocations
fell from 66.1K / 12.4 MiB to 257 / 124 KiB. The literal optimization only covers a discarded
assignment with a constant text suffix and unshared writable string binding.

Run this combined fixture through the same command to check the page policy:

```html
<script>var sum=0; for(var i=0;i<60000;i++){sum+=i;} console.log(sum);</script>
<script>while(true){}</script>
<script>console.log("alive")</script>
```

The original trace reported two instruction-count errors. The revised trace reports
`console 1799970000`, one `error instruction count`, then `console alive`.

## 3A.1: compact guest values

Baseline `60a1dc4` and final code, same [Blood harness](benchmark.md). Run with
`BLOOD_OFFLINE=1 BLOOD_JOBS=1 BLOOD_THREADS=1 nice -n 15 blood --frozen bench engine/js
--samples 5 --warmup-ms 100 --min-ms 100`. Medians include a fresh realm, compilation,
256-unit slices, collection under pressure and result validation. The benchmark realm
allows 64 million work units to finish the loop. Production limits are unchanged.
These are sequential measurements on a shared Mac; small differences can be noise.

| Script | Result | Before ns/iter | After ns/iter |
|---|---:|---:|---:|
| fib(20) | 6765 | 9,549,219 | 7,389,865 |
| fib(25) | 75025 | 96,965,167 | 82,063,583 |
| 1,000,000 integer additions | 499999500000 | 641,741,292 | 601,737,834 |

### Width experiment

Before finishing the general call and numeric paths, compare two builds differing in
operand/parameter stack encoding. Median ms of 13 alternating headless processes per
build, including startup. Use the first two inputs above and the two below.

```html
<script>function fib(n){return n<2?n:fib(n-1)+fib(n-2)} var total=0;for(var i=0;i<N;i++)total+=fib(20);console.log(total);</script>
<script>var n=0;for(var i=0;i<N;i++)n+=i;console.log(n);</script>
```

| Workload | N | 16 bytes | 8 bytes |
|---|---|---|---|
| fib(20) repetitions | 1 / 2 / 4 | 13.97 / 23.50 / 41.22 | 15.66 / 27.09 / 47.14 |
| Integer additions | 10K / 20K / 40K | 11.83 / 19.28 / 35.77 | 13.54 / 22.87 / 41.21 |
| Push | 1K / 2K / 4K | 5.56 / 6.93 / 10.16 | 5.62 / 7.15 / 10.22 |
| Named writes | 1K / 2K / 4K | 6.76 / 7.95 / 11.05 | 6.72 / 8.21 / 11.89 |

The experimental u64 canonicalized numeric NaNs and kept signed zero. An int32 fits
in a tagged payload; the experiment kept all numbers as doubles. Blood SlotMap keys
have odd live generations: restore the low bit and keep the other 31. A 16-bit cell
index therefore needs 47 payload bits; an 18-bit payload index needs 49 (two adjacent
tag ranges). Check historical slot indices because retired slots can exceed live counts.
The 48-bit host tag could not represent every public u64 ID. The packed stack passed
36 focused tests but required encoding and decoding around the existing enum operations.
Keep the 16-byte Copy enum: it was faster on both compute workloads and preserves all IDs.
The temporary packed implementation was discarded. This comparison does not measure a
fully packed interpreter.

References: Ladybird `3009d5e4` LibJS `Rust/src/layout/value.rs` (`Value`),
`Interpreter/interpreter.flap` (callee guards) and `Rust/src/interpreter/run.rs`
(`push_inline_frame`); WebKit `b543a040` `JSCJSValue.h` (`NumberTag`); Firefox
`8afc9fca` `js/public/Value.h` and `js/src/jsapi-tests/testValueNaN.cpp`
(`testValueCanonicalizeNaN`); V8 `ff634ebd` `docs/interpreter/interpreter-ignition.md`
(`RegisterList`). Exact-arity calls reuse contiguous caller slots; general calls copy
slots into bindings and the arguments object. Host and intrinsic APIs still own values.

### CPU profile after conversion

Repeat the fib HTML above with `fib(25)` in place of `fib(20)` in the console call,
15 complete script tags in one file to give the sampler time to attach. Run
`blood --frozen profile headless.main --sample --runs 1 --warmup 0 --limit 5 --
--input engine/js/profile.html`. Apple ARM64, 1,089/1,089 samples mapped at 1 kHz.

```text
 self   inclusive
19.6%   98.7%   js.run via page.turn
11.2%   57.8%   js.step via js.run
10.0%   16.8%   js.prepare via js.step
 6.2%    7.1%   js.observe via js.run
 6.2%    6.2%   retain<Op> via js.run
```
