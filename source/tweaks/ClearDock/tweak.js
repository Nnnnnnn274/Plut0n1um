// ClearDock - the dock's platter carries the glass, and its image view is the shadow. SpringBoard has its own
// methods to take the glass off a view and to put it back.
function apply(on) {
  const platters = views("SBFloatingDockPlatterView");
  if (!platters.length) return;
  const clear = on && !!pref("background");
  const hidden = on && !!pref("shadow");
  for (const platter of platters) {
    if (platter.sbh_hasGlass() === clear) {
      if (clear) {
        whenGone(platter, "sbh_applyDockGlass", 0);
        platter.sbh_removeGlass();
      } else {
        platter.sbh_applyDockGlass();
      }
    }
    for (const part of platter.subviews()) {
      if (String(part.class()) !== "UIImageView" || part.isHidden() === hidden) continue;
      if (hidden) whenGone(part, "setHidden:", 0);
      part.setHidden_(hidden);
    }
  }
}
let on = true;
apply(on);
onPrefs(() => apply(on));
onSwitch(state => { on = state; apply(on); });
every(5, () => apply(on));                              // a dock that was made later (another display, a rotation)
