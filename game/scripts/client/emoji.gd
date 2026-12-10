class_name Emoji
extends RefCounted
## The chat's emoji (M55): `:name:` typed in a line, the picker's grid. Drawn from the Noto Emoji
## font (monochrome, subset to exactly these code points) as a fallback of the body font, so they
## look the same everywhere. Text is expanded on the sender's client; the server only ever sees
## and relays plain characters.

## Name -> code point, in the picker's order.
const TABLE := {
	"smile": 0x1F600,
	"grin": 0x1F601,
	"laugh": 0x1F923,
	"joy": 0x1F602,
	"wink": 0x1F609,
	"blush": 0x1F60A,
	"love": 0x1F60D,
	"cool": 0x1F60E,
	"think": 0x1F914,
	"cry": 0x1F622,
	"sob": 0x1F62D,
	"angry": 0x1F620,
	"skull": 0x1F480,
	"ghost": 0x1F47B,
	"fire": 0x1F525,
	"heart": 0x2764,
	"broken": 0x1F494,
	"thumbsup": 0x1F44D,
	"thumbsdown": 0x1F44E,
	"clap": 0x1F44F,
	"wave": 0x1F44B,
	"ok": 0x1F44C,
	"pray": 0x1F64F,
	"muscle": 0x1F4AA,
	"eyes": 0x1F440,
	"sword": 0x2694,
	"shield": 0x1F6E1,
	"bow": 0x1F3F9,
	"axe": 0x1FA93,
	"crown": 0x1F451,
	"gem": 0x1F48E,
	"coin": 0x1FA99,
	"potion": 0x1F9EA,
	"tada": 0x1F389,
	"star": 0x2B50,
	"sun": 0x2600,
	"moon": 0x1F319,
	"snow": 0x2744,
	"wolf": 0x1F43A,
	"dragon": 0x1F409,
	"beer": 0x1F37A,
	"meat": 0x1F356,
	"crossbones": 0x2620,
	"warning": 0x26A0,
	"zzz": 0x1F4A4,
	"question": 0x2753,
	"exclaim": 0x2757,
}


## The character of an emoji name ("" when unknown).
static func glyph(emoji_name: String) -> String:
	return String.chr(TABLE[emoji_name]) if TABLE.has(emoji_name) else ""


## `:name:` of every known emoji replaced by its character; unknown names stay as typed.
static func expand(text: String) -> String:
	for emoji_name: String in TABLE:
		text = text.replace(":%s:" % emoji_name, glyph(emoji_name))
	return text
