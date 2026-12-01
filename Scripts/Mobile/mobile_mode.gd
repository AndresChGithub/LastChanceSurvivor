extends RefCounted

# Enable touch controls on Android or when previewing mobile mode on desktop.
static func is_enabled() -> bool:
	return OS.has_feature("android") or OS.has_feature("lcs_mobile") or OS.get_cmdline_user_args().has("--mobile-preview")
