#!/bin/sh
#
# SPDX-License-Identifier: BSD-3-Clause
#
# Copyright (c) 2018-2026, Christer Edwards <christer.edwards@gmail.com>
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
    error_notify "Usage: bastille up [option(s)]"
    cat << EOF

    Options:

    -u | --update     Update image(s) before deploying service(s).

EOF
    exit 1
}

# Handle options
OPT_UPDATE=0
while [ "$#" -gt 0 ]; do
    case "${1}" in
        -h|--help|help)
            usage
            ;;
        -u|--update)
            OPT_UPDATE=1
            shift
            ;;
        -*)
            error_exit "[ERROR]: Unknown Option: ${1}"
            ;;
        *)
            break
            ;;
    esac
done

# Verify parameter count
if [ "$#" -ne 0 ]; then
    usage
fi

FILE="${PWD}/bastille-compose.yml"
COMPOSE_CONF="${PWD}/bastille-compose.conf"
ENV_FILE="${PWD}/.env"
PROJECT_NAME="bastille"
SERVICE_HAS_VALUE=0

trap 'rm -f "${COMPOSE_CONF}"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Validate file existence
if [ ! -f "${FILE}" ]; then
    error_exit "[ERROR]: File not found: ${FILE}"
fi

indent_count() {

    local line="${1}"
    local indent="$(printf "%s" "${line}" | sed 's%[^ ].*%%' | wc -c | sed 's/ //g')"

    printf "%s\n" "${indent}"
}

shell_quote() {
    printf "'%s'" "$(printf '%s' "${1}" | sed "s/'/'\\\\''/g")"
}

expand_env_value() {
    local esc="$(printf '%s' "${1}" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/[$][$]/__BSL_DOLLAR__/g')"
    /usr/bin/env -i /bin/sh -c '
        eval "$1"
        eval "printf %s \"$2\""
    ' sh "${ENV_SAFE}" "${esc}" | sed 's/__BSL_DOLLAR__/$/g'
}

process_line() {

    local indent="${1}"
    local line="${2}"

    # Strip leading '-' character if present (this accumulates list items)
    if echo "${line}" | grep -Eq '^[[:blank:]]*\-'; then
        local line="$(printf "%s\n" "${line}" | sed -e 's%^[[:blank:]]*-[[:blank:]]*%%g' -e 's%^[[:blank:]]*%%g' -e 's%[[:blank:]][[:blank:]]*#.*%%g')"
        IS_LIST=1
    else
        local line="$(printf "%s\n" "${line}" | sed -e 's%^[[:blank:]]*%%g' -e 's%[[:blank:]][[:blank:]]*#.*%%g')"
        IS_LIST=0
    fi

    case "${IS_LIST}:${line}" in
        ?:*": "*)
            option="${line%%: *}"
            value="${line#*: }"
            ;;
        1:*)
            option="${line}"
            value="${line}"
            ;;
        0:*=*)
            option="${line%%=*}"
            value="${line#*=}"
            ;;
        0:*:*)
            option="${line%%:*}"
            value="${line#*:}"
            ;;
        *)
            option="${line}"
            value="${line}"
            ;;
    esac

    # Remove leading and trailing""
    local option="$(echo "${option}" | sed -e 's%^[[:blank:]]*"%%g' -e 's%"[[:blank:]]*$%%g')"
    local value="$(echo "${value}" | sed -e 's%^[[:blank:]]*"%%g' -e 's%"[[:blank:]]*$%%g')"

    # Expand ${...} in the value now that the line has been split
    case "${value}" in
        *'`'*|*'$('*) error_exit "[ERROR]: Command substitution is not supported: ${line}" ;;
        *'$'*) value="$(expand_env_value "${value}")" ;;
    esac

    if [ "${IS_LIST}" -eq 1 ] && [ "${SERVICE_HAS_VALUE}" -eq 1 ]; then
        error_exit "[ERROR]: Service already has an option defined: ${SERVICE_OPTION}:${SERVICE_VALUE}"
    fi

    case ${indent} in
        0)
            case "${option}" in
                project|name)
                    if [ -n "${value}" ]; then
                        PROJECT_NAME="${value}"
                    fi
                    ;;
                services)
                    PROJECT_SERVICES="$(grep '^  [^ #]' "${FILE}" | sed -e 's%^[[:blank:]]*%%g' -e 's%:.*$%%g' | paste -sd ' ' -)"
                    ;;
                *)
                    error_exit "[ERROR]: Invalid option: ${option}"
                    ;;
            esac
            ;;
        2)
            if [ "${IS_LIST}" -eq 1 ]; then
                error_exit "[ERROR]: Service names do not support lists (-): ${line}"
            fi
            SERVICE="${option}"
            SERVICE_OPTION=""
            SERVICE_HAS_VALUE=0
            echo "${PROJECT_NAME}.service=${SERVICE}" >> "${COMPOSE_CONF}"
            ;;            
        4)
            if [ "${IS_LIST}" -eq 1 ]; then
                error_exit "[ERROR]: List items must be indented under their option: ${line}"
            fi
            LIST_ITEM=0
            SERVICE_OPTION="${option}"
            if [ "${SERVICE_OPTION}" = "container_name" ]; then
                SERVICE_OPTION="name"
            fi
            SERVICE_VALUE="${value}"
            if [ -n "${SERVICE_VALUE}" ]; then
                SERVICE_HAS_VALUE=1
            else
                SERVICE_HAS_VALUE=0
            fi
            case "${SERVICE_OPTION}" in
                name|image|command|entrypoint) ;;
                network)
                    if [ -n "${SERVICE_VALUE}" ]; then
                        error_exit "[ERROR]: 'network' only supports nested values: ${line}"
                    fi
                    ;;
                environment|volumes|ports|depends_on)
                    if [ -n "${SERVICE_VALUE}" ]; then
                        error_exit "[ERROR]: '${SERVICE_OPTION}' only supports lists (-): ${line}"
                    fi
                    ;;
                *) error_exit "[ERROR]: Invalid service option: ${SERVICE_OPTION}" ;;
            esac
            if [ -n "${SERVICE_VALUE}" ]; then 
                echo "${PROJECT_NAME}.${SERVICE}.${SERVICE_OPTION}=${SERVICE_VALUE}" >> "${COMPOSE_CONF}"
            fi
            ;;
        6)
            LIST_OPTION="${option}"
            LIST_VALUE="${value}"
            RAW_LINE="${line}"
            case "${RAW_LINE}" in
                *'`'*|*'$('*) error_exit "[ERROR]: Command substitution is not supported: ${line}" ;;
                *'$'*) RAW_LINE="$(expand_env_value "${RAW_LINE}")" ;;
            esac
            if [ "${IS_LIST}" -eq 1 ]; then
                LIST_ITEM=$((LIST_ITEM + 1))
                case "${line}" in
                    *": "*) LIST_KEY="${LIST_ITEM}.${LIST_OPTION}" ;;
                    *)      LIST_KEY="${LIST_ITEM}" ;;
                esac
            else
                LIST_KEY="${LIST_OPTION}"
            fi
            case "${SERVICE_OPTION}" in
                name|image|command|entrypoint)
                    error_exit "[ERROR]: ${SERVICE_OPTION} does not support nested values: ${line}"
                    ;;
                network)
                    [ "${IS_LIST}" -eq 1 ] && error_exit "[ERROR]: network does not support lists (-): ${line}"
                    case "${LIST_OPTION}" in
                        mode)
                            case "${LIST_VALUE}" in
                                host|nat|shared|vnet|bridge) ;;
                                *) error_exit "[ERROR]: Invalid mode for ${LIST_OPTION}: ${LIST_VALUE}" ;;
                            esac
                            ;;
                        ip|interface|mac_type) ;;
                        *) error_exit "[ERROR]: Invalid option for ${SERVICE_OPTION}: ${LIST_OPTION}" ;;
                    esac
                    echo "${PROJECT_NAME}.${SERVICE}.${SERVICE_OPTION}.${LIST_OPTION}=${LIST_VALUE}" >> "${COMPOSE_CONF}"
                    ;;
                environment)
                    if [ "${IS_LIST}" -eq 1 ]; then
                        # List form: - KEY=VALUE
                        case "${RAW_LINE}" in
                            \"*\") RAW_LINE="${RAW_LINE#\"}"; RAW_LINE="${RAW_LINE%\"}" ;;
                        esac
                        case "${RAW_LINE}" in
                            *=*) ;;
                            *) error_exit "[ERROR]: 'environment' list items must be KEY=VALUE: ${line}" ;;
                        esac
                        case "${RAW_LINE%%=*}" in
                            ""|*[!A-Za-z0-9_]*) error_exit "[ERROR]: Invalid environment variable name: ${line}" ;;
                        esac
                        ENV_ENTRY="${RAW_LINE}"
                    else
                        # Map form: KEY: VALUE
                        case "${line}" in
                            *": "*) ;;
                            *) error_exit "[ERROR]: 'environment' without a dash must be KEY: VALUE: ${line}" ;;
                        esac
                        case "${LIST_OPTION}" in
                            ""|[0-9]*|*[!A-Za-z0-9_]*) error_exit "[ERROR]: Invalid environment variable name: ${LIST_OPTION}" ;;
                        esac
                        LIST_ITEM=$((LIST_ITEM + 1))
                        ENV_ENTRY="${LIST_OPTION}=${LIST_VALUE}"
                    fi
                    echo "${PROJECT_NAME}.${SERVICE}.${SERVICE_OPTION}.${LIST_ITEM}=${ENV_ENTRY}" >> "${COMPOSE_CONF}"
                    ;;
                volumes|depends_on)
                    [ "${IS_LIST}" -eq 0 ] && error_exit "[ERROR]: ${SERVICE_OPTION} only supports lists (-): ${line}"
                    RAW_LINE="$(echo "${RAW_LINE}" | sed -e 's%^[[:blank:]]*"%%g' -e 's%"[[:blank:]]*$%%g')"
                    case "${SERVICE_OPTION}" in
                        volumes)
                            case "${RAW_LINE}" in
                                *": "*|*:) error_exit "[ERROR]: 'volumes' options must be HOST:JAIL[:ro]: ${line}" ;;
                                *:*) ;;
                                *) error_exit "[ERROR]: 'volumes' options must be HOST:JAIL[:ro]: ${line}" ;;
                            esac
                            ;;
                        depends_on)
                            case "${RAW_LINE}" in
                                ""|*[!A-Za-z0-9_.-]*) error_exit "[ERROR]: Invalid service name in depends_on: ${line}" ;;
                            esac
                            ;;
                    esac
                    echo "${PROJECT_NAME}.${SERVICE}.${SERVICE_OPTION}.${LIST_ITEM}=${RAW_LINE}" >> "${COMPOSE_CONF}"
                    ;;
                ports)
                    [ "${IS_LIST}" -eq 0 ] && error_exit "[ERROR]: ports only supports lists (-): ${line}"
                    echo "${PROJECT_NAME}.${SERVICE}.${SERVICE_OPTION}.${LIST_KEY}=${LIST_VALUE}" >> "${COMPOSE_CONF}"
                    ;;
                *)
                    error_exit "[ERROR]: Invalid option: ${SERVICE_OPTION}"
                    ;;
            esac
            ;;
        8)
            if [ "${IS_LIST}" -eq 1 ]; then
                error_exit "[ERROR]: List items must be indented under their option: ${line}"
            fi
            if [ "${SERVICE_OPTION}" != "ports" ]; then
                error_exit "[ERROR]: Invalid indentation: ${line}"
            fi
            if [ "${LIST_ITEM}" -eq 0 ]; then
                error_exit "[ERROR]: Missing list item before: ${line}"
            fi
            case "${option}" in
                host|jail|protocol) ;;
                *) error_exit "[ERROR]: Invalid port option: ${option}" ;;
            esac
            echo "${PROJECT_NAME}.${SERVICE}.${SERVICE_OPTION}.${LIST_ITEM}.${option}=${value}" >> "${COMPOSE_CONF}"
            ;;
        *)
            error_exit "[ERROR]: Invalid indentation."
            ;;
    esac                        
}

ENV_SAFE=""
if [ -f "${ENV_FILE}" ]; then
    while IFS= read -r env_line || [ -n "${env_line}" ]; do
        env_line="$(printf '%s' "${env_line}" | tr -d '\r' | sed -e 's/^[[:blank:]]*//' -e 's/[[:blank:]]*$//')"
        case "${env_line}" in
            ""|"#"*) continue ;;
        esac
        env_line="${env_line#export }"
        case "${env_line}" in
            *=*) ;;
            *) continue ;;
        esac
        env_key="${env_line%%=*}"
        env_val="${env_line#*=}"
        case "${env_key}" in
            ""|[0-9]*|*[!A-Za-z0-9_]*) error_exit "[ERROR]: Invalid key in ${ENV_FILE}: ${env_key}" ;;
        esac
        case "${env_val}" in
            \"*\") env_val="${env_val#\"}"; env_val="${env_val%\"}" ;;
            \'*\') env_val="${env_val#\'}"; env_val="${env_val%\'}" ;;
            *) env_val="$(printf '%s' "${env_val}" | sed 's/[[:blank:]][[:blank:]]*#.*//')" ;;
        esac
        ENV_SAFE="${ENV_SAFE}${env_key}=$(shell_quote "${env_val}");"
    done < "${ENV_FILE}"
fi

# Process bastille-compose.yml
: > "${COMPOSE_CONF}"
while IFS= read -r line || [ -n "${line}" ]; do
    if printf '%s\n' "${line}" | grep -Eq '^[[:blank:]]*#'; then
        continue
    elif printf '%s\n' "${line}" | grep -Eq '^[[:blank:]]*$'; then
        continue
    fi
    indent="$(indent_count "${line}")"
    process_line "${indent}" "${line}" 
done < "${FILE}"

# Determine which services have 'depend' set
PROJECT_SERVICES_ORDER=""
PROJECT_SERVICES_PAIRS=""
if [ -z "${PROJECT_SERVICES}" ]; then
    error_exit "[ERROR]: No services defined."
fi
for service in ${PROJECT_SERVICES}; do
    PROJECT_SERVICES_PAIRS="$(printf '%s\n%s %s' "${PROJECT_SERVICES_PAIRS}" "${service}" "${service}")"
    depends="$(grep -E "^${PROJECT_NAME}\.${service}\.depends_on\.[0-9]+=" "${COMPOSE_CONF}" | cut -d"=" -f2)"
    for depend in ${depends}; do
        if ! echo "${PROJECT_SERVICES}" | tr ' ' '\n' | grep -qxw "${depend}"; then
            error_exit "[ERROR]: Service is not part of the stack: ${depend}"
        fi
        PROJECT_SERVICES_PAIRS="$(printf '%s\n%s %s' "${PROJECT_SERVICES_PAIRS}" "${depend}" "${service}")"
    done
done
PROJECT_SERVICES_ORDER="$(printf '%s\n' "${PROJECT_SERVICES_PAIRS}" | tsort -q)"

for service in ${PROJECT_SERVICES_ORDER}; do
    jail_name="$(grep -E "^${PROJECT_NAME}\.${service}\.name=" "${COMPOSE_CONF}" | cut -d"=" -f2-)"
    [ -z "${jail_name}" ] && error_exit "[ERROR]: No name specified for service: ${service}"
    mode="$(grep -E "^${PROJECT_NAME}\.${service}\.network\.mode=" "${COMPOSE_CONF}" | cut -d"=" -f2-)"
    ip="$(grep -E "^${PROJECT_NAME}\.${service}\.network\.ip=" "${COMPOSE_CONF}" | cut -d"=" -f2-)"
    interface="$(grep -E "^${PROJECT_NAME}\.${service}\.network\.interface=" "${COMPOSE_CONF}" | cut -d"=" -f2-)"
    mac_type="$(grep -E "^${PROJECT_NAME}\.${service}\.network\.mac_type=" "${COMPOSE_CONF}" | cut -d"=" -f2-)"
    image="$(grep -E "^${PROJECT_NAME}\.${service}\.image" "${COMPOSE_CONF}" | cut -d"=" -f2-)"
    [ -z "${image}" ] && error_exit "[ERROR]: No image specified for service: ${service}"
    command="$(grep -E "^${PROJECT_NAME}\.${service}\.command" "${COMPOSE_CONF}" | cut -d"=" -f2-)"
    entrypoint="$(grep -E "^${PROJECT_NAME}\.${service}\.entrypoint" "${COMPOSE_CONF}" | cut -d"=" -f2-)"

    # Update image if OPT_UPDATE=1
    if [ "${OPT_UPDATE}" -eq 1 ]; then
        info 1 "\nUpdating image: ${image}"
        bastille -q update "${image}" >/dev/null 2>/dev/null
    fi

    cmd="bastille create -O"
    if [ "${mode}" = "host" ]; then
        ip="inherit"
        interface=""
    elif [ "${mode}" = "nat" ]; then
        if [ -z "${ip}" ]; then
            error_exit "[ERROR]: NAT network mode requires an IP to be set."
        fi
    elif [ "${mode}" = "shared" ]; then
        if [ -z "${ip}" ]; then
            error_exit "[ERROR]: Shared network mode requires an IP to be set."
        fi
    elif [ "${mode}" = "vnet" ]; then
        if [ -z "${ip}" ]; then
            error_exit "[ERROR]: VNET network mode requires an IP to be set."
        else
            cmd="$(printf "%s %s" "${cmd}" "-V")"
        fi
    elif [ "${mode}" = "bridge" ]; then
        if [ -z "${ip}" ]; then
            error_exit "[ERROR]: Bridge network mode requires an IP to be set."
        else
            cmd="$(printf "%s %s" "${cmd}" "-B")"
        fi
    else
        error_exit "[ERROR]: No network mode defined for service: ${service}"
    fi
    if [ -n "${mac_type}" ]; then
        cmd="$(printf "%s %s %s" "${cmd}" "-M" "$(shell_quote "${mac_type}")")"
    fi
    # Environment
    env_args="$(grep -E "^${PROJECT_NAME}\.${service}\.environment\.[0-9]+=" "${COMPOSE_CONF}" | while IFS= read -r var; do
        var="${var#*=}"
        printf " --env %s" "$(shell_quote "${var}")"
    done)"
    cmd="${cmd}${env_args}"
    # Volumes
    vol_args="$(grep -E "^${PROJECT_NAME}\.${service}\.volumes\.[0-9]+=" "${COMPOSE_CONF}" | while IFS= read -r vol; do
        host_vol="$(printf "%s" "${vol}" | sed -e 's%^[^=]*=%%' -e 's%\"%%g' | awk -F":" '{print $1}')"
        jail_vol="$(printf "%s" "${vol}" | sed -e 's%^[^=]*=%%' -e 's%\"%%g' | cut -d":" -f2-)"
        printf " --volume %s %s" "$(shell_quote "${host_vol}")" "$(shell_quote "${jail_vol}")"
    done)"
    cmd="${cmd}${vol_args}"
    # Command
    if [ -n "${command}" ]; then
        if echo "${command}" | grep -q "\[.*\]"; then
            command="$(echo "${command}" | sed -e 's/,//g' -e 's/^\[//' -e 's/\]$//' -e 's/"//g')"
        fi
        cmd="$(printf "%s %s %s" "${cmd}" "--cmd" "$(shell_quote "${command}")")"
    fi
    # Entrypoint
    if [ -n "${entrypoint}" ]; then
        cmd="$(printf "%s %s %s" "${cmd}" "--entrypoint" "$(shell_quote "${entrypoint}")")"
    fi
    cmd="$(printf "%s %s" "${cmd}" "$(shell_quote "${jail_name}")")"
    cmd="$(printf "%s %s" "${cmd}" "$(shell_quote "${image}")")"
    cmd="$(printf "%s %s" "${cmd}" "$(shell_quote "${ip}")")"
    [ -n "${interface}" ] && cmd="$(printf "%s %s" "${cmd}" "$(shell_quote "${interface}")")"

    eval "${cmd}" || exit 1

    # RDR
    if [ "${mode}" = "nat" ]; then
        nums="$(grep -E "^${PROJECT_NAME}\.${service}\.ports\.[0-9]+[.=]" "${COMPOSE_CONF}" | sed -e 's/=.*//' -e 's/.*\.ports\.//' -e 's/\..*//' | sort -un)"
        for n in ${nums}; do
            if grep -Eq "^${PROJECT_NAME}\.${service}\.ports\.${n}=" "${COMPOSE_CONF}"; then
                port="$(grep -E "^${PROJECT_NAME}\.${service}\.ports\.${n}=" "${COMPOSE_CONF}" | cut -d"=" -f2-)"
                host_port="$(echo "${port}" | awk -F "/" '{print $1}' | awk -F":" '{print $1}')"
                jail_port="$(echo "${port}" | awk -F "/" '{print $1}' | awk -F":" '{print $2}')"
                proto="$(echo "${port}" | awk -F "/" '{print $2}')"
            else
                host_port="$(grep -E "^${PROJECT_NAME}\.${service}\.ports\.${n}\.host=" "${COMPOSE_CONF}" | cut -d"=" -f2-)"
                jail_port="$(grep -E "^${PROJECT_NAME}\.${service}\.ports\.${n}\.jail=" "${COMPOSE_CONF}" | cut -d"=" -f2-)"
                proto="$(grep -E "^${PROJECT_NAME}\.${service}\.ports\.${n}\.protocol=" "${COMPOSE_CONF}" | cut -d"=" -f2-)"
            fi
            if [ -z "${host_port}" ]; then
                error_exit "[ERROR]: Port option needs a host port."
            fi
            if [ -z "${jail_port}" ]; then
                error_exit "[ERROR]: Port option needs a jail port."
            fi
            if [ -z "${proto}" ]; then
                proto="tcp"
            fi
            bastille rdr "${jail_name}" "${proto}" "${host_port}" "${jail_port}"
        done
    fi

    # Depend
    if grep -Eq "^${PROJECT_NAME}\.${service}\.depends_on\.[0-9]+=" "${COMPOSE_CONF}"; then
        for depend_service in $(grep -E "^${PROJECT_NAME}\.${service}\.depends_on\.[0-9]+=" "${COMPOSE_CONF}" | cut -d"=" -f2- | sed 's/\"//g'); do
            depend_jail="$(grep -E "^${PROJECT_NAME}\.${depend_service}\.name=" "${COMPOSE_CONF}" | cut -d"=" -f2-)"
            sysrc -f "${bastille_jailsdir}/${jail_name}/settings.conf" depend+="${depend_jail}"
        done
    fi
done
