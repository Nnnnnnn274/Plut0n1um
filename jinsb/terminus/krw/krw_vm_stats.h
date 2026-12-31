// krw_vm_stats.h - fixed HOST_VM_INFO64 ABI for the kernels this engine
// targets. The SDK used to build the app may describe a smaller
// vm_statistics64 (the iOS 26.5 SDK has 62 words), while the pinned 24B156
// kernel's cache record is 0x1a0 bytes / 0x68 words. Keep the target layout
// independent of the build SDK.
#ifndef KRW_VM_STATS_H
#define KRW_VM_STATS_H

#include <mach/mach.h>
#include <stdint.h>

typedef struct {
    uint64_t words[0x34];
} KRWVMStatistics64;

#define KRW_HOST_VM_INFO64_COUNT ((mach_msg_type_number_t)0x68)

_Static_assert(sizeof(KRWVMStatistics64) == 0x1a0,
               "24B156 HOST_VM_INFO64 layout must be 0x1a0 bytes");
_Static_assert(KRW_HOST_VM_INFO64_COUNT == 0x68,
               "24B156 HOST_VM_INFO64 count must be 0x68 words");

#endif
