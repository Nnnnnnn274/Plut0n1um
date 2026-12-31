#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// The colours and fonts of the app. One warm plasma gradient (indigo -> violet -> coral) over a
// soft, aurora-tinted background; cards stay light (or deep charcoal in dark mode) so the colour
// belongs to the headers and to the icons.
@interface UIColor (PlutAppearance)
+ (UIColor *)plut_accent;
+ (UIColor *)plut_deepAccent;
+ (UIColor *)plut_gradientStart;
+ (UIColor *)plut_gradientMiddle;
+ (UIColor *)plut_gradientEnd;
+ (UIColor *)plut_background;
+ (UIColor *)plut_card;
+ (UIColor *)plut_cardElevated;
+ (UIColor *)plut_separator;
+ (UIColor *)plut_textSecondary;
+ (UIColor *)plut_textTertiary;
+ (UIColor *)plut_success;
+ (UIColor *)plut_warning;
+ (UIColor *)plut_danger;
@end

// A rounded system font (dynamic type aware).
UIFont *plut_font(CGFloat size, UIFontWeight weight, BOOL rounded);

// Icon helpers. plut_tile_image() draws a colourful rounded square with a white SF Symbol in it,
// which is what packages without an icon use (and what the built-in tweaks use).
NSArray<UIColor *> *plut_palette(NSInteger index);
NSInteger plut_palette_index(NSString * _Nullable key);
UIImage *plut_tile_image(NSString * _Nullable symbol, CGFloat side, NSInteger palette);
UIImage *plut_glass_tile_image(NSString * _Nullable symbol, CGFloat side);
UIImage *plut_rounded_image(UIImage *image, CGFloat side);

// The plasma gradient. PlutGradientView uses the full three-colour plasma gradient by default.
@interface PlutGradientView : UIView
@property (nonatomic, strong, readonly) CAGradientLayer *gradientLayer;
- (instancetype)initWithFrame:(CGRect)frame colors:(NSArray<UIColor *> *)colors;
@end

// A banner: the plasma gradient plus a soft highlight and two thin rings on the right.
@interface PlutBannerView : PlutGradientView
@end

// The page background: the grouped background colour with three very soft radial colour washes.
@interface PlutAuroraView : UIView
@end

// The standard row for a tweak or a package: a 46 pt rounded icon, a bold name, a quiet subtitle
// and whatever accessory views the caller puts on the right (switches, chevrons, buttons).
@interface PlutPackageCell : UITableViewCell
@property (nonatomic, strong, readonly) UIImageView *iconView;
@property (nonatomic, strong, readonly) UILabel *nameLabel, *subLabel;
- (void)setAccessoryItems:(NSArray<UIView *> *)items;
@end

// Table helpers for the inset-grouped lists.
void plut_style_table(UITableView *table);
void plut_style_cell(UITableViewCell *cell);
void plut_style_table_header(UIView *view);
void plut_style_table_footer(UIView *view);
void plut_size_table_header(UITableView *table);     // call from -viewDidLayoutSubviews

NS_ASSUME_NONNULL_END
