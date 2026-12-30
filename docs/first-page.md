# First offline page: when can the parser continue?

**Proposed acceptance test, still unimplemented.** A classic script queues two callbacks,
changes a box and returns. The first callback queues a third. The next HTML element must
remain absent until all three callbacks finish. The final box is **12 × 4 green pixels**.
Checking both the sequence and the image catches mistakes that either check alone would miss.

## Input

Give the [headless host](architecture.md#package-dependencies) these UTF-8 bytes with LF
line endings, `text/html; charset=utf-8`, a fresh document and one realm. Use a 16 × 8 CSS
pixel viewport, scale and zoom 1, no scrollbars and an opaque sRGB output. No textures,
fonts, external loads, speculative parser or timers are required. The script is guest input
for our [Blood interpreter](javascript.md).

```html
<!doctype html>
<html><head><title>Order</title>
<style>
html { background-color: #ffffff }
body { margin: 0 }
div { width: 4px; height: 4px; background-color: #ff0000 }
div[data-step="S"] { width: 8px; background-color: #0000ff }
div[data-step="SABC"] { width: 12px; background-color: #00ff00 }
</style></head><body>
<div id="box" data-step=""></div>
<script>
var box = document.getElementById("box");
function mark(letter) {
  if (document.getElementById("tail") !== null) letter = "!";
  box.setAttribute("data-step", box.getAttribute("data-step") + letter);
}
queueMicrotask(function () {
  mark("A");
  queueMicrotask(function () { mark("C"); });
});
queueMicrotask(function () { mark("B"); });
mark("S");
</script><span id="tail"></span>
</body></html>
```

## Expected trace

Record these milestones in order. Compare node identities within one run and use stable
labels across runs. Omit internal allocator IDs, time slices and input chunk counts.

| Milestone | `data-step` | Pending callbacks, oldest first | `tail` in tree |
|---|---|---|---|
| Tree builder reaches the script end tag | `""` | empty | no |
| Script finishes its synchronous statements | `S` | A, B | no |
| A returns | `SA` | B, C | no |
| B returns | `SAB` | C | no |
| C returns | `SABC` | empty | no |
| Parser inserts the span | `SABC` | empty | yes |

1. **HTML → page.** At the [script end tag][end], perform the conditional checkpoint
   before popping the script element. Here the queue is empty. Restore the insertion mode,
   save the insertion point and increment script nesting before preparing the script.
   Preparation can execute this inline script. Save parser state even when all input is present.
2. **Page → VM → bindings.** The VM suspends for [ID lookup][id], [attribute reads][read]
   and [writes][write]. Bindings preserve [DOMString code units][string] and the same node
   throughout. Registering a [microtask][queue] retains the callback and its execution
   context. It cannot run in the middle of `mark("S")`.
3. **Page → callbacks.** When [script cleanup][cleanup] empties the execution context stack,
   [drain the queue][drain]. Dequeue before [invoking][invoke] each callback. While the
   checkpoint is active, nested cleanup cannot start a second drain. A appends C behind B.
   Complete the checkpoint's cleanup steps and clear the guard before returning to the parser.
4. **Page → display.** Restore the parser's nesting level and insertion point and consume
   the span once. At the final rendering opportunity, match the [attribute selector][selector],
   compute style and [block geometry][block], paint and composite one committed revision.
   Verify the final DOM even if no later script asks for the span.

The page scheduler owns a single ordered microtask queue per event loop. The VM supplies
rooted JS jobs. The same queue will also accept promise reactions and DOM notifications.
Use explicit continuation frames for the suspended parser and callback execution. A CPU
yield can pause that work but cannot reorder it. Any queue or execution limit reached by
this fixture fails the run. Record the limiting resource and outstanding work.

## Independent checks

Use the box's top-left origin `(0, 0)`. For width `w`, color every pixel with `0 ≤ x < w`
and `0 ≤ y < 4` in the specified color, all others white. Compare all 128 pixels; a count
alone misses translation. All alpha bytes are 255. Each control is a separate final render.

| Input change | Final attribute | Rectangle | Colored / white pixels |
|---|---|---|---:|
| Empty the script body | `""` | 4 × 4 red | 16 / 112 |
| Remove both outer `queueMicrotask` calls, keep `mark("S")` | `S` | 8 × 4 blue | 32 / 96 |
| Original document | `SABC` | 12 × 4 green | 48 / 80 |

Replay the entire input, then split at every byte boundary, then supply one byte at a time.
Repeat with a collection at each safe point and a forced VM yield between host operations.
Require equal traces, trees, rectangles and pixels. Hold a reference to the same box across
each collection. Compare incremental style against a full rebuild from the final tree.

Deliberately resume before draining: a callback must write `!`. Push C to the front:
the result becomes `SACB`. Drop the last callback: the result stays `SAB`. Ignore attribute
invalidation after caching the red box: the trace can pass while the pixels fail.

## Cross-checks in the pinned sources

- [WPT's script checkpoint test][wpt] exercises FIFO order with chained promises, a timer
  and scrolling. It covers more APIs than this proposed fixture. Track its result separately.
- [Firefox][gecko] queues a checkpoint tree operation before its script operation.
- [Blink][blink] checks readiness again after a checkpoint for a pending blocking script;
  a callback can request another resource.
- [WebKit][webkit] guards the checkpoint against re-entry while the VM drains the queue.
- [Ladybird][ladybird] checks the empty execution stack and pops each microtask before
  running it. No queue borrow needs to survive a callback.

[end]: https://github.com/whatwg/html/blob/dfb63a41172a0a91253f9165cf6db69cd6a396ca/source#L151789-L151820
[cleanup]: https://github.com/whatwg/html/blob/dfb63a41172a0a91253f9165cf6db69cd6a396ca/source#L121809-L121822
[queue]: https://github.com/whatwg/html/blob/dfb63a41172a0a91253f9165cf6db69cd6a396ca/source#L133521-L133525
[drain]: https://github.com/whatwg/html/blob/dfb63a41172a0a91253f9165cf6db69cd6a396ca/source#L125370-L125420
[id]: https://github.com/whatwg/dom/blob/b86566b9cb3a6bd21feaf0ebc9e8c61a78f68111/dom.bs#L3399-L3409
[read]: https://github.com/whatwg/dom/blob/b86566b9cb3a6bd21feaf0ebc9e8c61a78f68111/dom.bs#L7761-L7772
[write]: https://github.com/whatwg/dom/blob/b86566b9cb3a6bd21feaf0ebc9e8c61a78f68111/dom.bs#L7792-L7843
[string]: https://github.com/whatwg/webidl/blob/b0b71950772e6e96a0ff06d79487fe4e2a1757f3/index.bs#L7845-L7867
[invoke]: https://github.com/whatwg/webidl/blob/b0b71950772e6e96a0ff06d79487fe4e2a1757f3/index.bs#L14737-L14819
[selector]: https://github.com/w3c/csswg-drafts/blob/a4b5689780f881b0fb495535ce5d3f6779a048f1/selectors-4/Overview.bs#L2017-L2031
[block]: https://github.com/w3c/csswg-drafts/blob/a4b5689780f881b0fb495535ce5d3f6779a048f1/css2/Overview.bs#L6691-L6708
[wpt]: https://github.com/web-platform-tests/wpt/blob/268d47fe0e5c674060fc32e088cf956d754715b0/html/webappapis/scripting/event-loops/microtask_after_script.html#L24-L54
[gecko]: https://github.com/mozilla-firefox/firefox/blob/8afc9fca075bc49997797979259f4752d5fb6672/parser/html/nsHtml5TreeBuilderCppSupplement.h#L1932-L1965
[blink]: https://github.com/chromium/chromium/blob/68e9406ef785931489caf6a0ba3fd2d4815a9126/third_party/blink/renderer/core/script/html_parser_script_runner.cc#L196-L225
[webkit]: https://github.com/WebKit/WebKit/blob/b543a040045354d10f0cdad7b953dc1211c72d91/Source/WebCore/dom/Microtasks.cpp#L69-L88
[ladybird]: https://github.com/LadybirdBrowser/ladybird/blob/3009d5e4cf406a68f0e7a92cba020ceb76ef7b52/Libraries/LibWeb/Bindings/Rust/src/html/microtask_queue.rs#L344-L410
