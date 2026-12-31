//  CylinderDriver.m - Cylinder for jinsb: which effect, on which home screens, and when to do it again.
//
//  The effect itself is ios-cylinder's (cylinder.m, cylinder_recorder.m, the Lua scripts of Cylinder / Cylinder
//  Reborn): the chosen script runs here over the user's own icon layout, what it does becomes Core Animation
//  keyframes, and SpringBoard moves through them as the pages scroll - with objects of its own, so nothing is
//  called in this app while a page turns, and the effect stays when the app is gone (a respring removes it).
//
//  What this file adds:
//    * the setting (the app's "Tweaks" tab): one effect, or "Off";
//    * the two-display iPhone: each display has a root folder view of its own; the effect is installed on every one
//      whose pages are as wide as their scroll view. (On the wide display two pages are side by side, and the
//      recorded animations assume one page per screen: that one is left alone, with a line in the log.)
//    * the animations belong to the places the icons had when they were recorded. When the layout changes (an icon
//      moved, a widget added, DuoMirror moving the grid) the effect is recorded again.
#import <UIKit/UIKit.h>
#import "cylinder.h"
#import "cylinder_recorder.h"
#import "cyl_remote.h"
#import "../Prefs.h"

void cylinder_use_folder_view(uint64_t folderView);     // cylinder.m
void jinsb_timer_handler(dispatch_source_t source, dispatch_block_t block);     // TweakRT.m

@interface NSObject (CylinderDriverPrivate)
- (NSArray *)iconListViews;
- (UIScrollView *)scrollView;
@end

#define CYL_TWEAK "Cylinder"
#define CYL_OFF   @"Off"

NSArray<NSString *> *jinsb_cylinder_options(void) { return [@[CYL_OFF] arrayByAddingObjectsFromArray:cyl_all_effects()]; }

static NSString *chosen(void) {
    NSString *e = rl_pref_string(CYL_TWEAK, "effect");
    return e.length && ![e isEqualToString:CYL_OFF] && [cyl_all_effects() containsObject:e] ? e : nil;
}

// What the recorded animations depend on: the pages and where their icons are.
static NSString *signature(NSArray<UIView *> *lists) {
    NSMutableString *s = [NSMutableString string];
    @try {
        [s appendFormat:@"%lu:", (unsigned long)lists.count];
        for (UIView *list in lists) {
            NSArray *subs = list.subviews; UIView *a = subs.firstObject, *b = subs.lastObject; CGPoint p = a ? a.center : CGPointZero, q = b ? b.center : CGPointZero;
            [s appendFormat:@"%lu(%.0f,%.0f;%.0f,%.0f)", (unsigned long)subs.count, p.x, p.y, q.x, q.y];
        }
    } @catch (id e) { return nil; }
    return s;
}

// 1 = one page per screen (what the recording assumes)
static BOOL one_page_per_screen(UIScrollView *scroll, UIView *first) {
    @try {
        CGFloat width = scroll.bounds.size.width;
        return width > 100 && first && first.bounds.size.width > 0.9 * width;
    } @catch (id e) { return NO; }
}

static NSMapTable<UIView *, NSString *> *gApplied;      // "effect|signature", or "Off" after removal
static void apply(void) {
    static NSArray *roots; static CFAbsoluteTime searched;
    BOOL search = !roots.count || CFAbsoluteTimeGetCurrent() - searched > 300.0;
    if (!search) { @try { for (UIView *v in roots) if (!v.window) { search = YES; break; } } @catch (id e) { search = YES; } }
    if (search) { roots = rl_find_views("SBRootFolderView"); searched = CFAbsoluteTimeGetCurrent(); }
    if (!gApplied) gApplied = [NSMapTable strongToStrongObjectsMapTable];
    NSString *effect = chosen();
    for (UIView *root in roots) {
        @try {
            NSString *has = [gApplied objectForKey:root];
            if (!effect && [has isEqualToString:CYL_OFF]) continue;
            if (!root.window) continue;
            UIScrollView *scroll = [root scrollView];
            if (scroll.isDragging || scroll.isDecelerating) continue;                 // not in the middle of a page turn
            NSArray<UIView *> *lists = effect ? [root iconListViews] : nil;
            NSString *sig = effect ? signature(lists) : nil;
            if (effect && (!sig || [[NSString stringWithFormat:@"%@|%@", effect, sig] isEqualToString:has])) continue;
            uint64_t remote = rl_as_proxy(root).remote; if (!remote) continue;
            cylinder_use_folder_view(remote);
            BOOL fits = !effect || one_page_per_screen(scroll, lists.firstObject);
            if (effect) rl_log(@"[Cylinder] %.0f pt wide home screen, layout %@", root.bounds.size.width, sig);
            BOOL ok;
            if (!fits) {
                rl_log(@"[Cylinder] a display with several pages side by side: left alone");
                ok = cylinder_stop_in_session();
            } else ok = effect ? cylinder_apply_in_session(effect) : cylinder_stop_in_session();
            cyl_remote_done();
            cylinder_use_folder_view(0);
            if (!effect) {
                if (ok) [gApplied setObject:CYL_OFF forKey:root];
                else [gApplied removeObjectForKey:root];
                continue;
            }
            // the signature is read again: installing lays every page out, which can itself change it
            NSString *after = signature([root iconListViews]) ?: sig;
            [gApplied setObject:[NSString stringWithFormat:@"%@|%@", ok || !fits ? effect : CYL_OFF, after] forKey:root];
            if (fits) rl_log(@"[Cylinder] %@ on a %.0f pt wide home screen: %@", cyl_effect_title(effect), root.bounds.size.width, ok ? @"installed" : @"not installed");
        } @catch (id e) { cylinder_use_folder_view(0); cyl_remote_done(); rl_log(@"[Cylinder] %@", e); }
    }
}

void jinsb_cylinder_start(void) {
    static dispatch_source_t timer; if (timer) return;
    timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, rl_tweak_queue());
    dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), 6 * NSEC_PER_SEC, NSEC_PER_SEC);
    jinsb_timer_handler(timer, ^{ if (g_rl_ready) apply(); });
    dispatch_resume(timer);
    rl_pref_changed(CYL_TWEAK, ^{ apply(); });
}
