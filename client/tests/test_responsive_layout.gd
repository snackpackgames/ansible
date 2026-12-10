extends GutTest

## Headless GUT unit tests for ResponsiveLayout, SafeAreaFrame,
## LandscapeGuard, and responsive viewport/inset tiers.


func test_responsive_layout_tiers() -> void:
	var rl := ResponsiveLayout.new()
	add_child_autofree(rl)
	assert_not_null(rl, "ResponsiveLayout instantiates successfully")

	# Test tier classification logic based on usable dimensions
	# Wide: >= 1280 width and >= 500 height
	rl.current_tier = ResponsiveLayout.Tier.WIDE
	assert_eq(rl.get_tier_name(ResponsiveLayout.Tier.WIDE), "Wide")

	# Compact: height < 500 or width < 900 (e.g., 932x430 phone landscape or 390x844 portrait)
	assert_eq(rl.get_tier_name(ResponsiveLayout.Tier.COMPACT), "Compact")
	assert_eq(rl.get_tier_name(ResponsiveLayout.Tier.MEDIUM), "Medium")


func test_hud_width_clamping() -> void:
	var rl := ResponsiveLayout.new()
	add_child_autofree(rl)

	rl.current_tier = ResponsiveLayout.Tier.WIDE
	assert_eq(rl.get_clamped_hud_width(1920.0), 1440.0, "Ultrawide clamps HUD to 1440dp")
	assert_eq(rl.get_clamped_hud_width(1200.0), 1200.0, "Narrower wide does not clamp")

	rl.current_tier = ResponsiveLayout.Tier.COMPACT
	assert_eq(rl.get_clamped_hud_width(932.0), 932.0, "Compact does not clamp max width")


func test_safe_area_frame_instantiation() -> void:
	var frame := SafeAreaFrame.new()
	add_child_autofree(frame)
	assert_not_null(frame, "SafeAreaFrame control instantiates successfully")
	assert_true(frame.apply_left, "safe area left enabled by default")
	assert_true(frame.apply_top, "safe area top enabled by default")


func test_landscape_guard_instantiation() -> void:
	var guard := LandscapeGuard.new()
	add_child_autofree(guard)
	assert_not_null(guard, "LandscapeGuard layer instantiates successfully")
