/* Proposed Sangbird transport ABI. All functions: main thread only, non-reentrant.
 * Every pointer is non-null and borrowed for the call unless stated otherwise.
 * Inputs are copied before return. Outputs are caller storage, written on OK only.
 * No callbacks. All text is length-delimited UTF-8 without NUL. */
#ifndef SANGBIRD_ENGINE_H
#define SANGBIRD_ENGINE_H
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif

#define SB_ABI_VERSION 1u
#define SB_VIEWS_MAX 8u
#define SB_COMMANDS_MAX 64u
#define SB_EVENTS_MAX 64u
#define SB_TITLE_BYTES_MAX 1024u
#define SB_TEXT_BYTES_MAX 8192u
#define SB_EDGE_PX_MAX 8192u
#define SB_PIXELS_MAX 16777216u
#define SB_QUIT_GRACE_MS 2000u
#define SB_REAP_TIMEOUT_MS 1000u
typedef struct sb_engine sb_engine;
typedef struct sb_view sb_view;
typedef struct sb_frame sb_frame;
enum { SB_OK, SB_INVALID, SB_FULL, SB_EMPTY, SB_LOST, SB_UNSUPPORTED, SB_STALE };
enum { SB_LOAD = 1, SB_BACK, SB_FORWARD, SB_RELOAD, SB_STOP, SB_RESIZE,
       SB_VISIBLE, SB_FOCUS, SB_MOVE, SB_DOWN, SB_UP, SB_WHEEL, SB_KEY_DOWN,
       SB_KEY_UP, SB_MARK, SB_COMMIT };
enum { SB_READY = 1, SB_FRAME, SB_TITLE, SB_ADDRESS, SB_LOADING, SB_HISTORY,
       SB_CURSOR, SB_CRASH, SB_IME };
enum { SB_ARROW, SB_HAND, SB_IBEAM, SB_CROSSHAIR };
enum { SB_NO_PHASE, SB_BEGIN, SB_CHANGE, SB_END, SB_CANCEL, SB_MOMENTUM };

/* All unused fields zero. Epochs nonzero, increasing on navigation or resize.
 * Sizes positive, scale 1000..4000 thousandths of a point's device scale. */
typedef struct sb_command {
    uint64_t document, viewport;
    uint32_t kind, width_px, height_px, scale_milli;
    int32_t x_px, y_px, screen_x_px, screen_y_px;
    int32_t dx_millipx, dy_millipx; /* positive right/down */
    uint32_t phase, button, buttons; /* left/right/middle bits 1/2/4 */
    uint32_t modifiers; /* shift/control/option/command bits 1/2/4/8 */
    uint32_t mac_keycode, scalar, repeat, enabled; /* booleans 0/1 */
    int32_t replacement_start_utf16, replacement_length_utf16;
    uint32_t text_bytes; /* load, mark or commit; <= SB_TEXT_BYTES_MAX */
} sb_command;

/* No pointers. value: loading boolean, history bits back=1 forward=2, or cursor.
 * IME caret in view pixels. Frame damage clipped to the frame. */
typedef struct sb_event {
    uint64_t route, document, viewport, frame_id;
    uint32_t kind, value, width_px, height_px, scale_milli;
    int32_t x_px, y_px;
    uint32_t rect_width_px, rect_height_px, text_bytes;
} sb_event;

/* Create one owned runtime or return NULL on version/start failure. Await READY. */
sb_engine *sb_start(uint32_t abi_version);
/* Consume after views and leases. Disconnect, kill Hub after grace, reap and join
 * within timeout. LOST requires process exit with the library still loaded. */
uint32_t sb_finish(sb_engine *engine);
/* Return owned view or NULL on exhaustion. Never reuse a nonzero route. */
sb_view *sb_open(sb_engine *engine, uint64_t route, uint64_t document);
/* Consume view, invalidate pending tokens; acquired leases survive until release. */
void sb_close(sb_view *view);
/* Enqueue atomically or return FULL without change. text nullable for zero bytes. */
uint32_t sb_send(sb_view *view, const sb_command *command, const uint8_t *text);
/* Deliver display timing, coalescing pending refreshes by display. */
uint32_t sb_refresh(sb_engine *engine, uint64_t display_id, uint64_t monotonic_ns,
                    uint64_t interval_ns);
/* Pop one event or EMPTY. text must hold SB_TEXT_BYTES_MAX. Queue overflow
 * invalidates the connection (sticky LOST); never silently discard a crash. */
uint32_t sb_next(sb_engine *engine, sb_event *event, uint8_t *text);
/* Consume latest token once; NULL if stale or one lease already held on view.
 * Unclaimed tokens expire on replacement, navigation, resize or close. */
sb_frame *sb_acquire(sb_view *view, uint64_t frame_id);
/* Borrow premultiplied sRGB BGRA8 MTLTexture until release. No ownership transfer. */
const void *sb_texture(sb_frame *frame);
/* Consume lease after last read or transfer to a retaining host for immutable copies. */
void sb_release(sb_frame *frame);
#ifdef __cplusplus
}
#endif
#endif
