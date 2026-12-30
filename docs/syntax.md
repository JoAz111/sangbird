# ECMAScript front end

Test262 `3bdf15a6`, language and built-ins. From the workspace root:

```sh
export PATH="$HOME/.blood/bin:$PATH" BLOOD_OFFLINE=1 BLOOD_JOBS=1 BLOOD_THREADS=1
nice -n 15 blood --frozen run syntaxtests.main -- /path/to/test262
```

The runner reads 47,995 non-fixture files in the two pinned directories. It records every
requested goal in `out/syntax.md` as a directory count or a path-specific failure.

| Stage | Accepted | Wrong rejection | Rejected | Wrong acceptance | Unavailable |
|---|---:|---:|---:|---:|---:|
| Inventory before lexing | 0 | 0 | 0 | 0 | 92718 |
| UTF-16 lexer + balanced pairs | 83744 | 36 | 465 | 8473 | 0 |
| Expression/statement AST before modules and semantic checks | 83001 | 779 | 3917 | 5021 | 0 |
| Module items and import phases | 83699 | 81 | 3642 | 5296 | 0 |
| Assignment targets, patterns, parameter and delete checks | 83695 | 85 | 6827 | 2111 | 0 |
| Scope layout and declaration instantiation | 83697 | 83 | 7729 | 1209 | 0 |
| Private environments, constructors and StringValue | 83697 | 83 | 8126 | 812 | 0 |
| Name environments, implicit arguments and duplicate functions | 83699 | 81 | 8132 | 806 | 0 |
| Exports, restricted positions and arrow contexts | 83732 | 48 | 8200 | 738 | 0 |
| Declaration lexical goals, nested labels and arrow parameters | 83742 | 38 | 8222 | 716 | 0 |
| Strict prologues, dynamic fallbacks and lexical receivers | 83742 | 38 | 8222 | 716 | 0 |

[Directory results and individual failures](../tools/syntaxtests/baseline.md) are the unfiltered
output. Run `diff -u tools/syntaxtests/baseline.md out/syntax.md` after the command above.
The runner treats only `negative.phase: parse` as a required rejection. It does not execute
harness code, resolve modules, or equate exhaustion with a syntax error. Strict script goals
use a mode bit so that a hashbang remains at offset zero.

- Accepted 83,742 / 83,780 (99.955%). Misses: 34 decorator and 4 auto-accessor variants.
- Rejected 8,222 / 8,938 (91.989%). All 716 misses are under `language/literals/regexp`
  or `built-ins/RegExp`. Excluding **all negatives** in those two subtrees removes 44 correct
  rejections as well: 8,178 / 8,178 outside them. This is a directory proxy for pattern
  validation; it also excludes lexical tests. No positive was excluded.

## Consumer contract

`syntax.parse(source: [u16], mode: syntax.Mode)` returns `syntax.Tree` or fails with
`syntax.Error { at, reason }`. Choose `.Script`, `.Strict` or `.Module`. Keep the original
source alongside the result. All offsets are UTF-16 code units, with an exclusive end.
A parser owns its work stacks. Inputs above 8,388,608 units and exhausted task budgets
(32 per token plus eight) return `limit`. Vectors scale with input; host allocation failure
is not recoverable here. Labels use intern-ID heads restored on scope exit.

### Reading a tree

`root` is a node ID. `nodes` are in postorder; every child ID is smaller than its parent.
Use `syntax.child(tree, node, i)` for `i < node.count`, or the range beginning at `first`
in `edges`. `parent` of the program and absent node bindings use `syntax.NO_ID` (u32).
`node.token` points to the operator or introducing token, `past` is the token cursor after
reduction. `parse_with_tokens` retains a log ending in `.End`. Template segments
include delimiters; `resume` distinguishes the part after an interpolation. Slice the source
for number, BigInt, regexp, template and string literals. A string's `cooked` ID is for name
comparisons where `valid_scalar` holds. Decode literal values from the source for execution.
`node.name` indexes `names`; zero is the empty spelling. `syntax.spelling` borrows
this spelling. Operator distinctions survive even where several operators share one kind.

- `Program` and `Block` list statements. `Statement` wraps an expression. `If` has test,
  consequent and optional alternate. `Do` has body then test. `While` and `With` have test
  or object then body. `For` has init, test, update, body or lhs, `Key` (in/of), rhs, body;
  `Empty` marks omissions. `Switch` has discriminant then interleaved `Case` and statements.
  `Try` has block, optional `Catch` and optional final block. A catch binding precedes its block.
- `Declaration` lists `Declarator` nodes, each with a binding or an `Assign` initializer.
  `role` distinguishes reads, writes, binding kinds and labels. `PATTERN` on arrays and objects
  signals destructuring. `Hole` is an elision; `Spread` in a pattern denotes rest.
- `Function` has an optional name, `Parameters`, body. `Arrow` has parameters then body.
  `Method` has key, parameters, block. `Class` has name and heritage (possibly `Empty`), then
  elements. `Field` has key and optional value. `syntax.detail(tree, node).private_key` points to the declaring private
  name node. Check `DECLARED`, `STATIC`, `GETTER`, `SETTER`, `CONSTRUCTOR`, `GENERATOR`, `ASYNC`
  flags; read strictness from the parameter and body rows. `PATTERN` on parameters means
  non-simple. Use the heritage child to determine whether a class is derived.
- Binary and assignment nodes have left then right; `Conditional` has test, yes, no. Unary and
  update have one operand (`POSTFIX` identifies trailing updates). `Call` and `New` begin with
  the callee. `Member` has receiver then key or index; check the operator token for computed
  access. `OPTIONAL` propagates through a chain. `Template` alternates segments and expressions,
  preceded by the tag when present. Object properties have key/value or a `SHORTHAND` child.
- `Import` and `Export` preserve declarations, specifiers, source and attribute pairs in order.
  Read the original tokens for aliases, default, re-export and phase syntax. `DynamicImport`
  contains its argument expressions. Linkage remains the module loader's responsibility.

### Storage

`scope` indexes `scopes`; scope zero is the script or module. `parent` follows lexical nesting,
`function` owns registers, `variable` receives var hoists. `binding` indexes `bindings` when
statically known. `Binding.node` is the first declaration (the owner for implicit arguments).

| Node storage | Operand |
|---|---|
| Local | `bindings[binding].index` in this function's `registers` |
| Captured | `syntax.detail(tree, node).hops` enclosing slot-bearing environments, then binding `index` within `slots` |
| Global | Interned name, possibly with a known script binding |
| Dynamic | Interned name; consult the runtime chain including with and sloppy direct eval |
| None | No ordinary variable access, e.g. a label or property key |

`environment` counts slot-bearing scopes including the current one. Zero hops selects the
nearest such environment. `captured` records cross-function references; eval visibility or
dynamic fallback can also force a slot. A loop's `fresh` requests a new environment per iteration
for captured or eval-visible loop bindings. `tdz` means use an uninitialized sentinel and check
reads until initialization runs. `initialized` is a source hint for simple initializers, never a
control-flow proof. Initialize destructuring targets in evaluation order. `uses_this`,
`uses_super`, `uses_arguments` and `direct_eval` are conservative. Arrows inherit the receiver
and `arguments_owner`. Calls spelled eval may still resolve to a different value at runtime.

## Evidence and limits

ECMA-262 `db75a09a00ea648ad4e66657162e7b43f21922f8`, §§9, 10.2.11, 12–16 and Annex B.
Ladybird `3009d5e4`, `Libraries/LibJS/Parser/Rust/src/expr.rs` (`parse_expression`) revisits
cover forms; `base.rs` (`note_use`, `close_scope`) resolves uses on scope closure. V8
`ff634ebd`, `src/parsing/parser-base.h` (`ParseAssignmentExpression`, `ParseClassLiteral`)
tracks expression context; `src/ast/scopes.cc` (`LookupWith`, `LookupSloppyEval`,
`AllocateVariablesRecursively`) separates lookup from allocation. Blood uses explicit jobs,
a reverse postorder role pass and per-name heads restored on scope exit. This avoids recursive
calls and keeps IDs stable across vector growth. Private class environments enter after heritage.
The parser selects slash goals (see 3A.3b below). Coverage beyond the pinned suite is not exhaustive. Since 3A.5 the [regexp package](regexp.md) validates literals and retains compiled programs. The 716 historical misses above are closed.

Unicode tables: `243a758f`, `unicodetools/data/ucd/18.0.0/DerivedCoreProperties.txt`.
Regenerate with `blood --frozen run syntaxtests.main -- --unicode PATH_TO_DERIVED_CORE_PROPERTIES`.
See [Unicode License V3](../engine/syntax/UNICODE.md).

## Reproduction and measurements

With the environment above:

```sh
nice -n 15 blood --frozen test engine/syntax
nice -n 15 blood --frozen test 'syntax.name stacks agree with lexical search' --seeds 128
nice -n 15 blood --frozen test 'syntax.malformed token sequences preserve source and tree bounds' --fuzz 1000
nice -n 15 blood --frozen run syntaxtests.main -- --stress
nice -n 15 blood --frozen profile syntaxtests.main --runs 1 --warmup 0 --no-checksum -- --stress
```

Single shared-machine run, ASCII bytes divided by elapsed time, including resolution and
excluding generation and UTF-16 conversion. The generated function returns a closure.

| Source | Bytes | ms | MB/s |
|---|---:|---:|---:|
| 100,000 nested parentheses | 200001 | 242.440 | 0.824 |
| 100,000 nested arrays | 200001 | 281.674 | 0.710 |
| Functions n | 250002 | 161.118 | 1.551 |
| Functions 2n | 500004 | 411.358 | 1.215 |
| Functions 4n | 1000008 | 903.357 | 1.106 |

The slow oracle walks parents and scans declarations per read. It checks lookup against the
produced scope layout; it cannot independently prove that the scope boundaries are correct.

## 3A.3b: scanner changes

**Consumer change:** `Token.mate` was removed. Traverse AST children for grouping. The parser
requests a division token by default and rescans `/`, `/=` or `}` when a primary expression or
template continuation is required. The script goal enables Annex B HTML comments during trivia
scanning, before `<` becomes a punctuator. Lookahead stops at ambiguous delimiters. Following
V8 `src/parsing/scanner.cc` (`ScanRegExpPattern`) and LibJS `Parser/Rust/src/lexer.rs`
(`rescan_regex`), the scanner never infers a slash goal from previous tokens. Like LibJS
`expr.rs` the parser reuses cover children, committing to parameters, group or call at `)`.

`--libraries ROOT` concatenates the UTF-16 module variants in filename order and passes each
source range to `syntax.parse` separately. File boundaries preserve module grammar. Timing
excludes input preparation and disposal of the returned trees. The initial release build
parsed 346 sources, 99,197,739 bytes in 4.414 s (22.47 MB/s). `/usr/bin/time -l` reported
680,624,128 bytes peak RSS including the concatenation. `--stress` before changes peaked at
152,420,352 bytes for a largest input of 1,000,008 ASCII bytes.

`Token.kind` remains the lexical category. **Added `Token.code: Code`** for every punctuator,
keyword and contextual word (`Other` for ordinary identifiers and literals). Check `escaped`
when a terminal requires literal spelling. Name IDs are local to the tree; punctuator spelling
IDs are reserved at creation. The ASCII scanner computes the name hash in the scan loop, checks
full spellings on hash hits and spills after 12 probes to a B-tree. Table growth reuses cached
hashes. This bounds work on hostile collisions without a random capability. See V8
`src/parsing/scanner-inl.h` (ASCII scan flags) and LibJS `lexer.rs` (`KEYWORD_KINDS`).

### 3A.3b consumer migration: compact AST

- `parse` now keeps **no token log**. `parse_with_tokens(source, mode)` retains the ordered
  tokens, including EOF. Both modes return identical node ordinals. Use the logged API for
  module syntax or verbatim terminal metadata. `node.token` and `past` remain token ordinals.
- `Node` is 64 bytes on arm64 (previously 104). `at`, `end`, `first`, `count`, `scope`, `token`,
  `past`, `binding`, `parent`, `name`, `extra` and edge entries are u32. Convert with `.to_u64()`
  for APIs taking u64. `child` still returns u64. Use `NO_ID` for missing `Node.parent` and
  `Node.binding`. Scope and binding table rows retain u64 IDs and `NONE`.
- Read `node.code`, `token_kind`, `escaped`, `name` or `spelling(tree, node)` directly.
  String name IDs are cooked when representable; preserve raw source for exact literals.
  `detail(tree, node)` returns sparse `hops` and `private_key` (default zero and `NONE`).
  Like Ladybird `Parser/Rust/src/columns.rs` (`AstColumns`), uncommon operands live separately.
  Fixed-size rows keep child traversal and the postorder layout familiar to existing consumers.

### Scope changes for bytecode

- `Binding.annex_target` on an eligible sloppy block function is the variable-environment
  binding to copy into **when execution reaches the function declaration**. `NONE` skips the
  copy. The synthetic var starts undefined. For a script, the host's global declaration checks
  still apply. A sloppy `if` arm gets an implicit block. ECMA-262 Annex B.3 and §10.2.11;
  compare V8 `src/ast/scopes.cc:HoistSloppyBlockFunctions` and LibJS `base.rs:process_hoists`.
  A second traversal records blockers per name, avoiding repeated walks to the var scope.
- `Scope.class_self` is a `.ClassSelf` binding in the class environment, even for a declaration
  with a separate mutable outer binding. Leave it uninitialized during heritage evaluation;
  initialize it with the class value before static initialization. See §15.7.14 and LibJS
  `base.rs:declare_class_name`.
- For an ordinary function, consult `Scope.uses_arguments` before materializing its implicit
  object. `arguments_binding` names its slot or register. Explicit parameters, lexical bindings
  and function declarations can shadow the name. `var arguments` shares the implicit value
  without parameter expressions. If `arguments_copy != NONE`, copy the parameter environment's
  value to that body binding after parameter initialization. See §10.2.11 and LibJS
  `base.rs:note_arguments_use`. Direct eval can force retention. The flag on an arrow signals
  use through `arguments_owner`, never creation of its own object.
- Label resolution uses the per-name active index and saved shadowed head, similar to LibJS
  `stmt.rs:parse_labeled`. A contiguous chain is marked once when it reaches a loop.

### Why functions remain eager

V8 `src/parsing/preparser.cc:PreParseFunction` gathers reusable scope data during parsing.
LibJS `base.rs:skip_function` imports capture names, with flags and receiver uses from a first-pass
index. Here the cover, private-name, declaration and scope passes depend on the completed node
rows, including parameter defaults and nested classes. Dropping rows after analysis would keep
the peak allocation and invalidate bytecode child IDs. Skipping construction would require a
separate semantic representation and a reparse contract with the bytecode consumer. This change
keeps eager analysis and stable IDs.

### 3A.3b reproduction and results

Use the offline environment above. `REAL` is the supplied external corpus root. No source
from it is checked in. The runner writes to the current workspace's `out/syntax.md`.

```sh
nice -n 15 blood --frozen build syntaxtests.main --release -o out/syntaxtests
nice -n 15 out/syntaxtests "$TEST262"
diff -u tools/syntaxtests/baseline.md out/syntax.md
nice -n 15 out/syntaxtests "$REAL"
node --input-type=module -e "$(sed "s@d+'/out/syntax.md'@'out/syntax.md'@" "$REAL/../cmp.mjs")" cmp "$REAL"
/usr/bin/time -l nice -n 15 out/syntaxtests --libraries "$REAL"
/usr/bin/time -l nice -n 15 out/syntaxtests --stress
nice -n 15 blood --frozen profile syntaxtests.main --release --sample --warmup 0 --runs 1 --no-checksum -- --libraries "$REAL"
```

Test262 output matches the checked-in baseline byte for byte. The supplied Node comparator
agrees on 2,341 of 2,344 goals. All 523 accepted goals across the original libraries parse.
Two of 350 originals (19, 264) use `import type` and fail both Node goals. The three extra
acceptances are invalid patterns in mutations 231/2 (module) and 267/2 (script and module).

Five separate release runs, median time per row. The library timer sums only successful
`syntax.parse` calls (348 modules, 100,606,458 UTF-8 bytes, 13,936,122 nodes). The shared host
varied from 2.357 to 2.566 seconds, median 2.486 s or **40.47 MB/s**. The 50 MB/s target
remains open. The release sample's leading self times were scan 6.6%, scope note 6.2%,
early errors 5.1%, trivia skip 4.6% and reduction 4.5%. The scanner including callees was 25.2%.

| Stress input | 10,000 levels | 20,000 levels | 40,000 levels |
|---|---:|---:|---:|
| Parenthesized group | 1.123 ms | 2.178 ms | 4.637 ms |
| Nested assignment cover ending in arrow | 2.841 ms | 5.855 ms | 12.168 ms |
| Distinct nested labels | 2.557 ms | 4.227 ms | 9.529 ms |

The 100,000-level parentheses and array samples took 13.619 and 10.948 ms. For a matched
memory comparison, create `out/memory/test/language/real/lib1_module.js` with 50,000 copies of
`var f = (a)=>a + 1;` followed by LF on each line. Run `/usr/bin/time -l` as above with
`--libraries out/memory`. The original 3A.3 parser with the benchmark driver and the final
parser both produced 500,001 nodes. Peak process RSS including input and runtime was 178,733,056
and 86,917,120 bytes respectively (178.73 and 86.92 bytes per ASCII source byte). Across the
whole corpus, peak RSS fell from 680,624,128 to 374,882,304 bytes including the input buffer;
that comparison also includes preallocating the runner's concatenation buffer.
