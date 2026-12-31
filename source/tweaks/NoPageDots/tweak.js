// NoPageDots
function apply(hide) {
  for (const dots of views("SBIconListPageControl")) {
    if (dots.isHidden() === hide) continue;
    if (hide) whenGone(dots, "setHidden:", 0);
    dots.setHidden_(hide);
  }
}
let on = true;
apply(on);
onSwitch(state => { on = state; apply(on); });
every(5, () => apply(on));
