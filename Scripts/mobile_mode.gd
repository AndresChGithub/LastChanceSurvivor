extends RefCounted

# Android uses touch controls automatically; the optional command-line flag
# lets us preview the layout on a desktop without changing the desktop build.
static func is_enabled() -> bool:
	return OS.has_feature("android") or OS.has_feature("lcs_mobile") or OS.get_cmdline_user_args().has("--mobile-preview")
