class_name CardMetrics
extends RefCounted

# Standard playing card proportions: 2.5 x 3.5
const CARD_ASPECT_RATIO := 2.5 / 3.5

# Default maximum card width.
const MAX_CARD_WIDTH := 220.0

# Calculate card dimensions from its desired width.
static func from_width(width: float) -> Vector2i:

	var card_height := width / CARD_ASPECT_RATIO

	return Vector2i(
		roundi(width),
		roundi(card_height)
	)


# Calculate suitable card width for a hand.
static func fit_hand(
	viewport_width: float,
	card_count: int,
	side_padding: float = 32.0,
	step_ratio: float = 0.38
) -> Vector2i:

	if card_count <= 0:
		return from_width(MAX_CARD_WIDTH)

	var available_width := viewport_width - side_padding * 2

	var divisor := 1.0 + (card_count - 1) * step_ratio

	var calculated_width := available_width / divisor

	var final_width := minf(calculated_width, MAX_CARD_WIDTH)

	return from_width(final_width)
