# REX-26: Month mode in the Week report

Status: done

## Desired output

In the Week view (REX-25), m switches between week mode and month mode. Month mode shows one calendar month, starting with the current month. It has the same counts as week mode, with one column per Monday-to-Sunday week that touches the month and a total for the month. A week column counts only the days in that month. In month mode, [ and ] go a month back and forward. r counts again and q closes the tab, as in week mode. FEATURES.md says so.

## Description

Reuse reports/counts.lua. Week mode stays as it is.
