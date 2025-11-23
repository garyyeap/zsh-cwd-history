# Scope history to the current working directory.
# Idea from https://github.com/jimhester/per-directory-history
# https://github.com/ericfreese/zsh-cwd-history
# v0.2.1
# Copyright (c) 2016 Eric Freese
# 
# Permission is hereby granted, free of charge, to any person
# obtaining a copy of this software and associated documentation
# files (the "Software"), to deal in the Software without
# restriction, including without limitation the rights to use,
# copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the
# Software is furnished to do so, subject to the following
# conditions:
# 
# The above copyright notice and this permission notice shall be
# included in all copies or substantial portions of the Software.
# 
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
# EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES
# OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
# NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT
# HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,
# WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
# FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR
# OTHER DEALINGS IN THE SOFTWARE.

#--------------------------------------------------------------------#
# Global Config Variables                                            #
#--------------------------------------------------------------------#

: "${ZSH_CWD_HISTORY_DIR:=$HOME/.zsh_cwd_history}"
: "${ZSH_CWD_HISTORY_SHOW_TOGGLE_MSG:=true}"
: "${ZSH_CWD_HISTORY_SHOW_CHPWD_MSG:=false}"
: "${ZSH_CWD_HISTORY_USE_LOCAL_HISTFILE:=false}"
: "${ZSH_CWD_HISTORY_LOCAL_FILENAME:=.zsh_cwd_history}"
: "${ZSH_CWD_HISTORY_PROMPT_LEGACY_MIGRATION:=true}"
: "${ZSH_CWD_HISTORY_PROMPT_DELETE_LEGACY_AFTER_MIGRATION:=true}"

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

#--------------------------------------------------------------------#
# Display a Message                                                  #
#--------------------------------------------------------------------#

_zsh_cwd_history_message() {
	local message=$1

	if zle; then
		zle -Rc "" $message
	else
		echo $message
	fi
}

#--------------------------------------------------------------------#
# Toggle Widget                                                      #
#--------------------------------------------------------------------#

# Implementation for toggle widget
_zsh_cwd_history_toggle() {
	if [ "$HISTFILE" = "$_ZSH_CWD_HISTORY_ORIG_HISTFILE" ]; then
		# Switch to the cwd histfile
		_zsh_cwd_history_switch_histfile $(_zsh_cwd_history_histfile_for_cwd)

		# Add back the cwd hook
		_zsh_cwd_history_add_cwd_hook

		# Show message if necessary
		if $ZSH_CWD_HISTORY_SHOW_TOGGLE_MSG; then
			_zsh_cwd_history_message "Using cwd histfile: $HISTFILE"
		fi
	else
		# Switch to the original histfile
		_zsh_cwd_history_switch_histfile $_ZSH_CWD_HISTORY_ORIG_HISTFILE

		# Temporarily remove the cwd hook
		_zsh_cwd_history_remove_cwd_hook

		# Show message if necessary
		if $ZSH_CWD_HISTORY_SHOW_TOGGLE_MSG; then
			_zsh_cwd_history_message "Using original histfile: $HISTFILE"
		fi
	fi
}

# Create the toggle widget
zle -N cwd-history-toggle _zsh_cwd_history_toggle

#--------------------------------------------------------------------#
# Zsh Hooks                                                          #
#--------------------------------------------------------------------#

# Initialize on first prompt, then remove the precmd hook
_zsh_cwd_history_initialize() {
	# Simulate initial chpwd
	_zsh_cwd_history_cwd_changed

	# Add a hook to switch histfiles on chpwd
	_zsh_cwd_history_add_cwd_hook

	# Remove the precmd hook
	add-zsh-hook -d precmd _zsh_cwd_history_initialize
}

# Load history for current working directory when changing dirs
_zsh_cwd_history_cwd_changed() {
	if $ZSH_CWD_HISTORY_USE_LOCAL_HISTFILE; then
		_zsh_cwd_history_prompt_legacy_migration
	fi
	local cwd_histfile=$(_zsh_cwd_history_histfile_for_cwd)

	# Save a reference to any original histfile from outside our dir
	if ! _zsh_cwd_history_histfile_is_managed "$HISTFILE"; then
		_ZSH_CWD_HISTORY_ORIG_HISTFILE="$HISTFILE"
	fi

	# Switch the histfile
	_zsh_cwd_history_switch_histfile $cwd_histfile

	# Show message if necessary
	if $ZSH_CWD_HISTORY_SHOW_CHPWD_MSG; then
		_zsh_cwd_history_message "Using cwd histfile: $HISTFILE"
	fi
}

# Add the chpwd hook
_zsh_cwd_history_add_cwd_hook() {
	add-zsh-hook chpwd _zsh_cwd_history_cwd_changed
}

# Remove the chpwd hook
_zsh_cwd_history_remove_cwd_hook() {
	add-zsh-hook -d chpwd _zsh_cwd_history_cwd_changed
}

autoload -Uz add-zsh-hook
add-zsh-hook precmd _zsh_cwd_history_initialize
