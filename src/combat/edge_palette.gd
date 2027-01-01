extends RefCounted

## Text needs a light tint over the scenery. A lit weapon needs the
## saturated core of the same hue or additive facets turn almost white.
const E := EBTypes.Element
const LABEL := {
	E.NONE: Color("#d8e1ee"), E.FIRE: Color("#ff9066"), E.ICE: Color("#84e6ff"),
	E.SHOCK: Color("#ffdb70"), E.POISON: Color("#9be08b"), E.LIGHT: Color("#fff0b9"),
	E.DARK: Color("#cbadff"), E.DRAIN: Color("#ff8193"), E.SPECTRUM: Color.WHITE,
}
const EDGE := {
	E.NONE: Color("#d8e1ee"), E.FIRE: Color("#ff460b"), E.ICE: Color("#16c9ff"),
	E.SHOCK: Color("#ffcf13"), E.POISON: Color("#61fa25"), E.LIGHT: Color("#ffdc7c"),
	E.DARK: Color("#983bff"), E.DRAIN: Color("#ff164a"), E.SPECTRUM: Color.WHITE,
}
