// Native window operations with no callbacks into Blood.
#include <mach/mach.h>
#include <time.h>

// Only this process; RSS includes mapped surfaces. CPU is summed across threads.
uint64_t sb_usage(uint64_t *rss) {
    mach_task_basic_info_data_t info = {0};
    mach_msg_type_number_t count = MACH_TASK_BASIC_INFO_COUNT;
    if (task_info(mach_task_self(), MACH_TASK_BASIC_INFO, (task_info_t)&info, &count)
        != KERN_SUCCESS) return 0;
    *rss = info.resident_size;
    return clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID);
}
