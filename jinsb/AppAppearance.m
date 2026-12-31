#import "AppAppearance.h"
#import <QuartzCore/QuartzCore.h>

@implementation PlutGradientView
+ (Class)layerClass { return CAGradientLayer.class; }

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    CAGradientLayer *gradient = (CAGradientLayer *)self.layer;
    gradient.colors = @[(id)[UIColor colorWithRed:0.75 green:0.24 blue:0.07 alpha:1].CGColor,
                        (id)[UIColor colorWithRed:0.72 green:0.06 blue:0.19 alpha:1].CGColor];
    gradient.startPoint = CGPointMake(0, 0);
    gradient.endPoint = CGPointMake(1, 1);
    return self;
}
@end

void plut_style_table(UITableView *table) {
    table.backgroundColor = UIColor.systemGroupedBackgroundColor;
    PlutGradientView *wash = [[PlutGradientView alloc] initWithFrame:table.bounds];
    wash.alpha = 0.12;
    table.backgroundView = wash;
}
