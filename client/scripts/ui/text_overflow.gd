class_name TextOverflow
extends RefCounted
## Tiered overflow resilience helpers matching the locked Starlight Ink UI contract:
## - Tight chrome: single-line shrink-to-fit (-2sp floor) + OVERRUN_TRIM_ELLIPSIS + inspect tooltip.
## - Interactive list rows: 2-line AUTOWRAP_WORD_SMART with flexible >= 48dp row height.
## - Prose & descriptions: free wrapping inside vertical ScrollContainer (~65ch measure cap on Wide).

const DEFAULT_MIN_SHRINK_DELTA: int = 2
const DEFAULT_MIN_ROW_HEIGHT_DP: float = 48.0
const DEFAULT_PROSE_MAX_CHARS: int = 65
const DEFAULT_TIGHT_CHROME_MIN_SP: int = 12


## Configure a tight-chrome label (CTB turn chips, status tags, AIM/COMMIT/BACK CTAs, compact Squad names).
## Applies single-line ellipsis truncation and stores the full unclipped string for hover/long-press inspect.
static func configure_tight_chrome(
	label: Label,
	base_font_size: int,
	max_width: float = -1.0,
	min_shrink_delta: int = DEFAULT_MIN_SHRINK_DELTA
) -> int:
	if label == null:
		return base_font_size
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.max_lines_visible = 1
	label.tooltip_text = label.text
	label.set_meta("full_unclipped_text", label.text)
	return fit_single_line_label(label, base_font_size, max_width, min_shrink_delta)


## Gently shrink a single-line label down to (base_font_size - min_shrink_delta) to fit max_width
## before relying on OVERRUN_TRIM_ELLIPSIS. Returns the applied font size.
static func fit_single_line_label(
	label: Label,
	base_font_size: int,
	max_width: float,
	min_shrink_delta: int = DEFAULT_MIN_SHRINK_DELTA
) -> int:
	if label == null:
		return base_font_size
	var applied_size: int = maxi(DEFAULT_TIGHT_CHROME_MIN_SP, base_font_size)
	if max_width <= 0.0:
		label.add_theme_font_size_override("font_size", applied_size)
		return applied_size

	var font: Font = label.get_theme_font("font")
	if font == null:
		font = ThemeDB.fallback_font

	var min_size: int = maxi(DEFAULT_TIGHT_CHROME_MIN_SP, applied_size - maxi(0, min_shrink_delta))
	if font != null:
		while applied_size > min_size:
			var measured := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, applied_size)
			if measured.x <= max_width:
				break
			applied_size -= 1

	label.add_theme_font_size_override("font_size", applied_size)
	return applied_size


## Configure an interactive list row label (Command List skills, Narrative choices, Outpost rows)
## for up to 2 lines of smart word wrap with >= 48dp flexible touch height.
static func configure_list_row(label: Label, min_row_height: float = DEFAULT_MIN_ROW_HEIGHT_DP) -> void:
	if label == null:
		return
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.max_lines_visible = 2
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size.y = maxf(label.custom_minimum_size.y, min_row_height)
	label.tooltip_text = label.text
	label.set_meta("full_unclipped_text", label.text)


## Configure a prose/description label (Narrative story cards, skill/POI/Scar details)
## for free vertical wrapping with an optional ~65ch measure cap on Wide viewports.
static func configure_prose(
	label: Label,
	is_wide: bool = true,
	font_size: int = 16,
	max_chars: int = DEFAULT_PROSE_MAX_CHARS
) -> float:
	if label == null:
		return 0.0
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.max_lines_visible = -1
	label.clip_text = false
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	if is_wide:
		var font: Font = label.get_theme_font("font")
		if font == null:
			font = ThemeDB.fallback_font
		var measure_px: float = get_prose_max_width(font, font_size, max_chars)
		label.custom_minimum_size.x = minf(label.custom_minimum_size.x, measure_px)
		label.set_meta("prose_max_width_px", measure_px)
		return measure_px

	label.set_meta("prose_max_width_px", 0.0)
	return 0.0


## Compute the pixel width corresponding to ~max_chars (default 65ch) for a given font and size.
static func get_prose_max_width(font: Font, font_size: int, max_chars: int = DEFAULT_PROSE_MAX_CHARS) -> float:
	var ch_width: float = float(font_size) * 0.55
	if font != null:
		var sample := font.get_string_size("0", HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
		if sample.x > 0.0:
			ch_width = sample.x
	return roundf(ch_width * float(maxi(1, max_chars)))
