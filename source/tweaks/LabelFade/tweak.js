// LabelFade - every label opacity SpringBoard sets is scaled by the setting.
function readOpacity() { return Number(pref("opacity")) / 100; }
let opacity = readOpacity();
hook("SBIconView", "setIconLabelAlpha:", (self, orig, alpha) => {
  orig(alpha * opacity);
});
// The icons that are on screen already: set their opacity again (it passes through the hook above; with the
// tweak switched off the hook passes the value on unchanged, so this also puts the labels back).
function refresh() { for (const icon of views("SBIconView")) icon.setIconLabelAlpha_(1); }
function updateOpacity() { opacity = readOpacity(); refresh(); }
refresh();
onPrefs(updateOpacity);
onSwitch(enabled => { if (enabled) updateOpacity(); else refresh(); });
