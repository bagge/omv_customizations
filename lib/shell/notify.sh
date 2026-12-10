#!/usr/bin/env bash

send_notification() {
    local subject=$1 body=$2

    if [[ -z ${MAIL_TO:-} ]]; then
        log WARN "MAIL_TO is empty; notification not sent: $subject"
        return 0
    fi
    if [[ ! -x ${SENDMAIL_PATH:-/usr/sbin/sendmail} ]]; then
        log ERROR "Notification transport is unavailable: ${SENDMAIL_PATH:-/usr/sbin/sendmail}"
        return 1
    fi

    {
        printf 'To: %s\n' "$MAIL_TO"
        [[ -n ${MAIL_FROM:-} ]] && printf 'From: %s\n' "$MAIL_FROM"
        printf 'Subject: %s\n' "$subject"
        printf 'Content-Type: text/plain; charset=UTF-8\n'
        printf '\n%s\n' "$body"
    } | "${SENDMAIL_PATH:-/usr/sbin/sendmail}" -t
}

