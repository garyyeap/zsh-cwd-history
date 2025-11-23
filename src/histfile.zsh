
#--------------------------------------------------------------------#
# Histfile Helper Functions                                          #
#--------------------------------------------------------------------#

typeset -gA _ZSH_CWD_HISTORY_MIGRATION_PROMPTED

# Echo the name of the history file to use for current working dir
_zsh_cwd_history_histfile_for_cwd() {
	if $ZSH_CWD_HISTORY_USE_LOCAL_HISTFILE; then
		_zsh_cwd_history_local_histfile_for_cwd
	else
		_zsh_cwd_history_legacy_histfile_for_cwd
	fi
}

_zsh_cwd_history_local_histfile_for_cwd() {
	echo "${PWD:A}/$ZSH_CWD_HISTORY_LOCAL_FILENAME"
}

_zsh_cwd_history_legacy_histfile_for_cwd() {
	echo "$ZSH_CWD_HISTORY_DIR/.hist-$(echo "${PWD:A}" | md5 -q)"
}

_zsh_cwd_history_prompt_legacy_migration() {
	if ! $ZSH_CWD_HISTORY_USE_LOCAL_HISTFILE; then
		return
	fi
	if ! $ZSH_CWD_HISTORY_PROMPT_LEGACY_MIGRATION; then
		return
	fi
	local local_histfile=$(_zsh_cwd_history_local_histfile_for_cwd)
	if [ -e "$local_histfile" ]; then
		return
	fi
	local legacy_histfile=$(_zsh_cwd_history_legacy_histfile_for_cwd)
	if [ ! -f "$legacy_histfile" ]; then
		return
	fi
	local legacy_key=${legacy_histfile:A}
	if [ -n "${_ZSH_CWD_HISTORY_MIGRATION_PROMPTED[$legacy_key]}" ]; then
		return
	fi
	_ZSH_CWD_HISTORY_MIGRATION_PROMPTED[$legacy_key]=1

	local prompt="Migrate legacy cwd history from $legacy_histfile to $local_histfile? [y/N] "
	local reply
	if [ -t 0 ]; then
		if read -q "reply?$prompt"; then
			echo
			if cp "$legacy_histfile" "$local_histfile"; then
				_zsh_cwd_history_message "Migrated legacy cwd history to $local_histfile"
				_zsh_cwd_history_prompt_delete_legacy_histfile "$legacy_histfile"
			else
				_zsh_cwd_history_message "Failed to migrate legacy cwd history from $legacy_histfile"
			fi
		else
			echo
			_zsh_cwd_history_message "Skipping legacy cwd history migration for $PWD"
		fi
	else
		_zsh_cwd_history_message "Legacy cwd history found at $legacy_histfile. Copy it to $local_histfile if desired."
	fi
}

_zsh_cwd_history_prompt_delete_legacy_histfile() {
	local legacy_histfile=$1
	if ! $ZSH_CWD_HISTORY_PROMPT_DELETE_LEGACY_AFTER_MIGRATION; then
		return
	fi
	if [ ! -e "$legacy_histfile" ]; then
		return
	fi
	if [ ! -t 0 ]; then
		_zsh_cwd_history_message "Legacy cwd history remains at $legacy_histfile. Remove it manually if desired."
		return
	fi
	local delete_prompt="Delete legacy cwd history at $legacy_histfile now? [y/N] "
	local delete_reply
	if read -q "delete_reply?$delete_prompt"; then
		echo
		if rm -f "$legacy_histfile"; then
			_zsh_cwd_history_message "Deleted legacy cwd history $legacy_histfile"
		else
			_zsh_cwd_history_message "Failed to delete legacy cwd history $legacy_histfile"
		fi
	else
		echo
		_zsh_cwd_history_message "Keeping legacy cwd history at $legacy_histfile"
	fi
}

# Determine whether a histfile is managed by this plugin
_zsh_cwd_history_histfile_is_managed() {
	local histfile=${1:A}
	if [ "${histfile:h}" = "$ZSH_CWD_HISTORY_DIR" ]; then
		return 0
	fi
	if [ "${histfile:t}" = "$ZSH_CWD_HISTORY_LOCAL_FILENAME" ]; then
		return 0
	fi
	return 1
}

# Switch to a new history file, writing to the old one
_zsh_cwd_history_switch_histfile() {
	local new_histfile=$1

	# Write old histfile
	fc -P

	# Read new histfile
	fc -p "$new_histfile"
}
