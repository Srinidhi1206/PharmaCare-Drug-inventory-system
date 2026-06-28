# =============================================================================
# fix.R — DEPRECATED one-off dev migration script
# =============================================================================
# This script was a temporary find/replace patch used once during early
# development to normalize a `user_id` filter expression across the
# modules/*.R files. That fix is now baked into the codebase permanently
# (every module filters with `user_id == as.numeric(user_session$user_id)`),
# so this script no longer needs to run and is kept only for project history.
#
# Do NOT run this file — it is not part of the application and is not
# sourced by app.R, ui.R, or server.R.
# =============================================================================
