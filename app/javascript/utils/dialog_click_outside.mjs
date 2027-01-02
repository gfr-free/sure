// A click closes a dialog only when it landed outside the content and the press
// that produced it did not start inside the content. Selecting text inside the
// dialog and releasing the mouse over the backdrop fires a click on the backdrop,
// which must not be treated as a click outside. A control that removes itself on
// click (such as a "remove row" button) is no longer in the content when the
// click reaches the dialog, so a detached target never counts as outside.
export function shouldCloseOnClick(pressTarget, clickTarget, content) {
  if (pressTarget && content.contains(pressTarget)) return false;
  if (clickTarget?.isConnected === false) return false;
  return !content.contains(clickTarget);
}
