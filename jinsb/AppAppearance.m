#import "AppAppearance.h"
#import <QuartzCore/QuartzCore.h>

static UIColor *plut_hex(uint32_t rgb) {
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0 green:((rgb >> 8) & 0xFF) / 255.0 blue:(rgb & 0xFF) / 255.0 alpha:1.0];
}

static UIColor *plut_dynamic(uint32_t light, uint32_t dark) {
    UIColor *l = plut_hex(light), *d = plut_hex(dark);
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        return traits.userInterfaceStyle == UIUserInterfaceStyleDark ? d : l;
    }];
}

@implementation UIColor (PlutAppearance)
+ (UIColor *)plut_accent { return plut_dynamic(0x5B5CF6, 0x9E97FF); }
+ (UIColor *)plut_deepAccent { return plut_hex(0x2B1A80); }
+ (UIColor *)plut_gradientStart { return plut_hex(0x4F3DF5); }
+ (UIColor *)plut_gradientMiddle { return plut_hex(0x9B3DF2); }
+ (UIColor *)plut_gradientEnd { return plut_hex(0xFF6A4D); }
+ (UIColor *)plut_background { return plut_dynamic(0xF5F4FB, 0x09080F); }
+ (UIColor *)plut_card { return plut_dynamic(0xFFFFFF, 0x16141F); }
+ (UIColor *)plut_cardElevated { return plut_dynamic(0xFFFFFF, 0x1E1B2B); }
+ (UIColor *)plut_separator { return plut_dynamic(0xE7E4F1, 0x2B273A); }
+ (UIColor *)plut_textSecondary { return plut_dynamic(0x6C6880, 0xA29DB8); }
+ (UIColor *)plut_textTertiary { return plut_dynamic(0x9D98B0, 0x746F8A); }
+ (UIColor *)plut_success { return plut_dynamic(0x16A34A, 0x4ADE80); }
+ (UIColor *)plut_warning { return plut_dynamic(0xD97706, 0xFBBF24); }
+ (UIColor *)plut_danger { return plut_dynamic(0xDC2626, 0xFF6369); }
@end

UIFont *plut_font(CGFloat size, UIFontWeight weight, BOOL rounded) {
    UIFont *font = [UIFont systemFontOfSize:size weight:weight];
    if (rounded) {
        UIFontDescriptor *descriptor = [font.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
        if (descriptor) font = [UIFont fontWithDescriptor:descriptor size:size];
    }
    return [[UIFontMetrics defaultMetrics] scaledFontForFont:font];
}

static NSArray<UIColor *> *plut_plasma_colors(void) {
    static NSArray<UIColor *> *colors; static dispatch_once_t once;
    dispatch_once(&once, ^{ colors = @[[UIColor plut_gradientStart], [UIColor plut_gradientMiddle], [UIColor plut_gradientEnd]]; });
    return colors;
}

NSArray<UIColor *> *plut_palette(NSInteger index) {
    static NSArray<NSArray<UIColor *> *> *palettes; static dispatch_once_t once;
    dispatch_once(&once, ^{ palettes = @[
        plut_plasma_colors(),
        @[plut_hex(0x0EA5E9), plut_hex(0x3B82F6), plut_hex(0x6366F1)],       // ocean
        @[plut_hex(0xF59E0B), plut_hex(0xF43F5E), plut_hex(0xA855F7)],       // sunset
        @[plut_hex(0x10B981), plut_hex(0x14B8A6), plut_hex(0x3B82F6)],       // mint
        @[plut_hex(0x8B5CF6), plut_hex(0xD946EF), plut_hex(0xFB7185)],       // orchid
        @[plut_hex(0xFBBF24), plut_hex(0xFB923C), plut_hex(0xF43F5E)],       // ember
        @[plut_hex(0x06B6D4), plut_hex(0x6366F1), plut_hex(0x8B5CF6)],       // nebula
    ]; });
    NSInteger count = (NSInteger)palettes.count;
    return palettes[((index % count) + count) % count];
}

NSInteger plut_palette_index(NSString *key) {
    NSUInteger hash = 0;
    for (NSUInteger i = 0; i < key.length; i++) hash = hash * 31 + [key characterAtIndex:i];
    return (NSInteger)(hash % 7);
}

// Draws the common rounded symbol tile. `glass` makes the translucent white tile used on banners.
static UIImage *plut_symbol_tile(NSString *symbol, CGFloat side, NSArray<UIColor *> *colors, BOOL glass) {
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
    format.opaque = NO;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side) format:format];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGContextRef ctx = context.CGContext;
        CGRect rect = CGRectMake(0, 0, side, side);
        CGFloat radius = side * (glass ? 0.28 : 0.27);
        UIBezierPath *clip = [UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:radius];
        [clip addClip];
        if (glass) {
            [[UIColor colorWithWhite:1 alpha:0.17] setFill]; UIRectFill(rect);
            [[UIColor colorWithWhite:1 alpha:0.28] setStroke]; clip.lineWidth = MAX(1.0, side * 0.012); [clip stroke];
        } else {
            CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
            NSArray *cgColors = @[(__bridge id)colors[0].CGColor, (__bridge id)colors[1].CGColor, (__bridge id)colors[2].CGColor];
            CGFloat locations[3] = {0.0, 0.52, 1.0};
            CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)cgColors, locations);
            if (gradient) {
                CGContextDrawLinearGradient(ctx, gradient, CGPointMake(0, 0), CGPointMake(side, side),
                                            kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
                CGGradientRelease(gradient);
            }
            CGColorSpaceRelease(space);
            // A soft highlight across the top gives the tile a glossy, dimensional finish.
            [[UIColor colorWithWhite:1 alpha:0.20] setFill];
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(-side * 0.25, -side * 0.72, side * 1.5, side * 1.25)] fill];
        }
        if (symbol.length) {
            UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:side * (glass ? 0.40 : 0.43) weight:UIImageSymbolWeightSemibold];
            UIImage *glyph = [[UIImage systemImageNamed:symbol withConfiguration:config] imageWithTintColor:UIColor.whiteColor renderingMode:UIImageRenderingModeAlwaysOriginal];
            if (glyph && !glass) CGContextSetShadowWithColor(ctx, CGSizeMake(0, side * 0.015), side * 0.06, [UIColor colorWithWhite:0 alpha:0.20].CGColor);
            CGSize size = glyph.size;
            [glyph drawInRect:CGRectMake((side - size.width) / 2.0, (side - size.height) / 2.0, size.width, size.height)];
        }
    }];
}

UIImage *plut_tile_image(NSString *symbol, CGFloat side, NSInteger palette) {
    return plut_symbol_tile(symbol, side, plut_palette(palette), NO);
}

UIImage *plut_glass_tile_image(NSString *symbol, CGFloat side) {
    return plut_symbol_tile(symbol, side, plut_plasma_colors(), YES);
}

UIImage *plut_rounded_image(UIImage *image, CGFloat side) {
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
    format.opaque = NO;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side) format:format];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, side, side) cornerRadius:side * 0.225] addClip];
        [image drawInRect:CGRectMake(0, 0, side, side)];
    }];
}

// ---------------- the plasma gradient ----------------

@implementation PlutGradientView
+ (Class)layerClass { return CAGradientLayer.class; }
- (CAGradientLayer *)gradientLayer { return (CAGradientLayer *)self.layer; }

- (instancetype)initWithFrame:(CGRect)frame {
    return [self initWithFrame:frame colors:plut_plasma_colors()];
}

- (instancetype)initWithFrame:(CGRect)frame colors:(NSArray<UIColor *> *)colors {
    if (!(self = [super initWithFrame:frame])) return nil;
    if (!colors.count) colors = plut_plasma_colors();
    CAGradientLayer *gradient = self.gradientLayer;
    NSMutableArray *cgColors = [NSMutableArray arrayWithCapacity:colors.count];
    for (UIColor *color in colors) [cgColors addObject:(id)color.CGColor];
    gradient.colors = cgColors;
    gradient.locations = colors.count >= 3 ? @[@0.0, @0.52, @1.0] : colors.count == 2 ? @[@0.0, @1.0] : @[@0.0];
    gradient.startPoint = CGPointMake(0, 0);
    gradient.endPoint = CGPointMake(1, 1);
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    if (!(self = [super initWithCoder:coder])) return nil;
    CAGradientLayer *gradient = self.gradientLayer;
    gradient.colors = @[(id)[UIColor plut_gradientStart].CGColor, (id)[UIColor plut_gradientMiddle].CGColor, (id)[UIColor plut_gradientEnd].CGColor];
    gradient.locations = @[@0.0, @0.52, @1.0];
    gradient.startPoint = CGPointMake(0, 0);
    gradient.endPoint = CGPointMake(1, 1);
    return self;
}
@end

// ---------------- the banner ----------------

@implementation PlutBannerView {
    CAGradientLayer *_glow;
    CAShapeLayer *_ring1, *_ring2;
}

- (instancetype)initWithFrame:(CGRect)frame colors:(NSArray<UIColor *> *)colors {
    if (!(self = [super initWithFrame:frame colors:colors])) return nil;
    self.layer.cornerRadius = 28;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;
    self.userInteractionEnabled = YES;

    _glow = [CAGradientLayer layer];
    _glow.type = kCAGradientLayerRadial;
    _glow.colors = @[(id)[UIColor colorWithWhite:1 alpha:0.24].CGColor, (id)[UIColor colorWithWhite:1 alpha:0].CGColor];
    _glow.locations = @[@0.0, @1.0];
    _glow.startPoint = CGPointMake(0.92, 0.02);
    _glow.endPoint = CGPointMake(0.05, 1.10);
    [self.layer addSublayer:_glow];

    _ring1 = [CAShapeLayer layer];
    _ring1.fillColor = UIColor.clearColor.CGColor;
    _ring1.strokeColor = [UIColor colorWithWhite:1 alpha:0.13].CGColor;
    _ring1.lineWidth = 1.4;
    [self.layer addSublayer:_ring1];

    _ring2 = [CAShapeLayer layer];
    _ring2.fillColor = UIColor.clearColor.CGColor;
    _ring2.strokeColor = [UIColor colorWithWhite:1 alpha:0.08].CGColor;
    _ring2.lineWidth = 1.2;
    [self.layer addSublayer:_ring2];

    [self setNeedsLayout];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds), height = CGRectGetHeight(self.bounds);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _glow.frame = self.bounds;
    CGFloat cx = width - 20.0, cy = 14.0;
    CGFloat r1 = MIN(MAX(height * 0.52, 62.0), 112.0), r2 = r1 * 1.48;
    _ring1.path = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx - r1, cy - r1, r1 * 2.0, r1 * 2.0)].CGPath;
    _ring2.path = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx - r2, cy - r2, r2 * 2.0, r2 * 2.0)].CGPath;
    [CATransaction commit];
}
@end

// ---------------- the aurora background ----------------

@implementation PlutAuroraView {
    CAGradientLayer *_violet, *_indigo, *_coral;
    BOOL _dark;
    BOOL _tinted;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    self.backgroundColor = [UIColor plut_background];
    _violet = [self blob];
    _indigo = [self blob];
    _coral = [self blob];
    return self;
}

- (CAGradientLayer *)blob {
    CAGradientLayer *layer = [CAGradientLayer layer];
    layer.type = kCAGradientLayerRadial;
    layer.startPoint = CGPointMake(0.5, 0.5);
    layer.endPoint = CGPointMake(1.0, 1.0);
    layer.locations = @[@0.0, @0.55, @1.0];
    [self.layer addSublayer:layer];
    return layer;
}

- (void)tintBlob:(CAGradientLayer *)blob color:(UIColor *)color alpha:(CGFloat)alpha {
    blob.colors = @[(id)[color colorWithAlphaComponent:alpha].CGColor,
                    (id)[color colorWithAlphaComponent:alpha * 0.38].CGColor,
                    (id)[color colorWithAlphaComponent:0].CGColor];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    BOOL dark = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    if (!_tinted || dark != _dark) {
        _dark = dark; _tinted = YES;
        [self tintBlob:_violet color:[UIColor plut_gradientMiddle] alpha:dark ? 0.34 : 0.18];
        [self tintBlob:_indigo color:[UIColor plut_gradientStart] alpha:dark ? 0.30 : 0.13];
        [self tintBlob:_coral color:[UIColor plut_gradientEnd] alpha:dark ? 0.20 : 0.11];
    }
    CGFloat w = CGRectGetWidth(self.bounds), h = CGRectGetHeight(self.bounds);
    if (w <= 0 || h <= 0) return;
    CGFloat big = MIN(MAX(w, 360.0), 640.0);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _violet.frame = CGRectMake(w - big * 0.52, -big * 0.40, big, big);
    _indigo.frame = CGRectMake(-big * 0.44, h * 0.30 - big * 0.28, big * 0.86, big * 0.86);
    _coral.frame = CGRectMake(w - big * 0.58, h - big * 0.40, big * 0.80, big * 0.80);
    [CATransaction commit];
}
@end

// ---------------- the package row ----------------

@implementation PlutPackageCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuse {
    if (!(self = [super initWithStyle:style reuseIdentifier:reuse])) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleDefault;
    _iconView = [UIImageView new];
    _iconView.contentMode = UIViewContentModeScaleAspectFit;
    _iconView.translatesAutoresizingMaskIntoConstraints = NO;
    _iconView.isAccessibilityElement = NO;
    _nameLabel = [UILabel new];
    _nameLabel.font = plut_font(16, UIFontWeightSemibold, YES);
    _nameLabel.textColor = UIColor.labelColor;
    _nameLabel.numberOfLines = 2;
    _subLabel = [UILabel new];
    _subLabel.font = plut_font(13, UIFontWeightMedium, YES);
    _subLabel.textColor = [UIColor plut_textSecondary];
    _subLabel.numberOfLines = 2;
    UIStackView *texts = [[UIStackView alloc] initWithArrangedSubviews:@[_nameLabel, _subLabel]];
    texts.axis = UILayoutConstraintAxisVertical;
    texts.spacing = 2;
    texts.alignment = UIStackViewAlignmentLeading;
    texts.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:_iconView];
    [self.contentView addSubview:texts];
    UILayoutGuide *g = self.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_iconView.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
        [_iconView.centerYAnchor constraintEqualToAnchor:g.centerYAnchor],
        [_iconView.widthAnchor constraintEqualToConstant:46],
        [_iconView.heightAnchor constraintEqualToConstant:46],
        [_iconView.topAnchor constraintGreaterThanOrEqualToAnchor:g.topAnchor constant:12],
        [_iconView.bottomAnchor constraintLessThanOrEqualToAnchor:g.bottomAnchor constant:-12],
        [texts.leadingAnchor constraintEqualToAnchor:_iconView.trailingAnchor constant:12],
        [texts.trailingAnchor constraintLessThanOrEqualToAnchor:g.trailingAnchor],
        [texts.centerYAnchor constraintEqualToAnchor:g.centerYAnchor],
        [texts.topAnchor constraintGreaterThanOrEqualToAnchor:g.topAnchor constant:10],
        [texts.bottomAnchor constraintLessThanOrEqualToAnchor:g.bottomAnchor constant:-10],
        [self.contentView.heightAnchor constraintGreaterThanOrEqualToConstant:70],
    ]];
    return self;
}
- (void)setAccessoryItems:(NSArray<UIView *> *)items {
    if (!items.count) { self.accessoryView = nil; return; }
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:items];
    stack.spacing = 8;
    stack.alignment = UIStackViewAlignmentCenter;
    CGSize size = [stack systemLayoutSizeFittingSize:UILayoutFittingCompressedSize];
    stack.frame = (CGRect){CGPointZero, size};
    self.accessoryView = stack;
}
@end

// ---------------- tables ----------------

void plut_style_table(UITableView *table) {
    table.backgroundColor = UIColor.clearColor;
    PlutAuroraView *aurora = [[PlutAuroraView alloc] initWithFrame:table.bounds];
    aurora.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    table.backgroundView = aurora;
    table.separatorColor = [UIColor plut_separator];
    table.tintColor = [UIColor plut_accent];
    table.sectionHeaderTopPadding = 18;
    table.showsVerticalScrollIndicator = NO;
    table.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
}

void plut_style_cell(UITableViewCell *cell) {
    cell.backgroundColor = [UIColor plut_card];
    cell.contentView.backgroundColor = UIColor.clearColor;
    cell.textLabel.font = plut_font(16, UIFontWeightSemibold, YES);
    cell.textLabel.textColor = UIColor.labelColor;
    cell.detailTextLabel.font = plut_font(13, UIFontWeightMedium, YES);
    cell.detailTextLabel.textColor = [UIColor plut_textSecondary];
    cell.tintColor = [UIColor plut_accent];
}

void plut_style_table_header(UIView *view) {
    if (![view isKindOfClass:UITableViewHeaderFooterView.class]) return;
    UITableViewHeaderFooterView *header = (UITableViewHeaderFooterView *)view;
    header.contentView.backgroundColor = UIColor.clearColor;
    header.textLabel.text = [header.textLabel.text uppercaseString];
    header.textLabel.font = plut_font(12, UIFontWeightBold, YES);
    header.textLabel.textColor = [UIColor plut_textSecondary];
}

void plut_style_table_footer(UIView *view) {
    if (![view isKindOfClass:UITableViewHeaderFooterView.class]) return;
    UITableViewHeaderFooterView *footer = (UITableViewHeaderFooterView *)view;
    footer.contentView.backgroundColor = UIColor.clearColor;
    footer.textLabel.font = plut_font(12, UIFontWeightMedium, NO);
    footer.textLabel.textColor = [UIColor plut_textTertiary];
    footer.textLabel.numberOfLines = 0;
}

void plut_size_table_header(UITableView *table) {
    UIView *header = table.tableHeaderView;
    if (!header) return;
    CGFloat width = CGRectGetWidth(table.bounds);
    if (width <= 0) return;
    CGSize fit = [header systemLayoutSizeFittingSize:CGSizeMake(width, 0) withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    CGFloat height = MAX(1.0, ceil(fit.height));
    CGRect frame = header.frame;
    if (fabs(CGRectGetWidth(frame) - width) < 0.5 && fabs(CGRectGetHeight(frame) - height) < 0.5) return;
    frame.size = CGSizeMake(width, height);
    header.frame = frame;
    table.tableHeaderView = header;
}
