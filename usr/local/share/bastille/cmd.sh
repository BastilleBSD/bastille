#!/bin/sh
#
# SPDX-License-Identifier: BSD-3-Clause
#
# Copyright (c) 2018-2025, Christer Edwards <christer.edwards@gmail.com>
# All rights reserved.
#
# Redistribution and use in source and binary forms, with or without
# modification, are permitted provided that the following conditions are met:
#
# * Redistributions of source code must retain the above copyright notice, this
#   list of conditions and the following disclaimer.
#
# * Redistributions in binary form must reproduce the above copyright notice,
#   this list of conditions and the following disclaimer in the documentation
#   and/or other materials provided with the distribution.
#
# * Neither the name of the copyright holder nor the names of its
#   contributors may be used to endorse or promote products derived from
#   this software without specific prior written permission.
#
# THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
# AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
# IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
# DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE
# FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
# DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
# SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER
# CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY,
# OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
# OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

. /usr/local/share/bastille/common.sh

usage() {
    error_notify "Usage: bastille cmd [option(s)] TARGET COMMAND"
    cat << EOF

    Options:

    -a | --auto      Auto mode. Start/stop jail(s) if required.

EOF
    exit 1
}

# Handle options
AUTO=0
while [ "$#" -gt 0 ]; do
    case "${1}" in
	-h|--help|help)
	    usage
	    ;;
	-a|--auto)
	    AUTO=1
	    shift
	    ;;
    -*)
        error_exit "[ERROR]: Unknown Option: \"${1}\"" ;;

    *)
        break
        ;;
    esac
done

# Verify parameter count
if [ $# -eq 0 ]; then
    usage
fi

TARGET="${1}"
shift 1
ERRORS=0

bastille_root_check
set_target "${TARGET}"

for jail in ${JAILS}; do

    # Validate jail state
    check_target_is_running "${jail}" || if [ "${AUTO}" -eq 1 ]; then
        bastille start "${jail}"
    else
        info 1 "\n[${jail}]:"
        error_notify "Jail is not running."
        error_continue "Use [-a|--auto] to auto-start the jail."
    fi

    info 1 "\n[${jail}]:"

    check_fib "${jail}"
    # Allow executing commands on linux jails
    if grep -qw "linsysfs" "${bastille_jailsdir}/${jail}/fstab"; then
        ${SETFIB} jexec -l -u root "${jail}" "$@"
    elif [ -f "${bastille_jailsdir}/${jail}/env" ]; then
        workingdir="$(grep -o 'jexec.* -d "/[^"]*"' "${bastille_jailsdir}/${jail}/jail.conf" | grep -o '"/[^"]*"' | sed 's/"//g' | head -n 1)"
        [ -z "${workingdir}" ] && workingdir="/"
        ${SETFIB} env -i sh -c "set -a; . \"${bastille_jailsdir}/${jail}/env\"; jexec -u root -d \"${workingdir}\" \"${jail}\" \"\$@\"" sh "$@"
    else
        ${SETFIB} jexec -l -U root "${jail}" "$@"
    fi

    if [ "$?" -ne 0 ]; then
        ERRORS=$((ERRORS + 1))
    fi

done

if [ "${ERRORS}" -ne 0 ]; then
    error_exit "[ERROR]: Command failed on ${ERRORS} jails."
fi