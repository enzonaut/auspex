// The desktop keys list. The rows come from keys-data.js, which
// `auspex keys render` makes from config/hypr. Do not edit that file.

import { View, div } from "gpui-kit";
import { v_flex, h_flex } from "gpui-base";
import { theme } from "herdr";
import { KEYS } from "./keys-data.js";

export const HERDR_KEYS = [
  ["CTRL + SHIFT + P", "Command palette (herdr)"],
  ["CTRL + ?", "herdr's own keys"],
  ["SUPER + /", "This list anywhere"],
];

function heading(t, text) {
  return div()
    .px(10)
    .pt(10)
    .pb(4)
    .font_family("Marcellus SC")
    .text_size(13)
    .text_color(t.muted)
    .child(`[ ${text} ]`);
}

function row(t, [key, text]) {
  return h_flex()
    .h(26)
    .px(10)
    .items_center()
    .text_size(13)
    .child(div().w(200).flex_none().text_color(t.foreground).font_bold().child(key))
    .child(div().text_color(t.foreground).child(text));
}

function section(t, title, rows) {
  return [heading(t, title), ...rows.map(row.bind(null, t))];
}

export default class AuspexKeys extends View {
  render() {
    const t = theme();
    return v_flex()
      .id("auspex-keys")
      .size_full()
      .min_h(0)
      .bg(t.chrome)
      .overflow_y_scroll()
      .children([...section(t, "HERDR", HERDR_KEYS), ...section(t, "DESKTOP", KEYS)]);
  }
}
