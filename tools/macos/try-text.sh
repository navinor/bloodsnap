#!/bin/bash
# Types accents in two steps and Chinese with Apple's Pinyin input method, and compares the picture with the same text typed directly.
source "$(dirname "$0")/checks.sh"

"$driver" scene 100 120 400 300 &
start_app

# Runs the given steps in an empty text next to the test window, and keeps a picture as $1.
write() {
  drive key 19 cmd shift
  drive await
  drive click 300 270
  sleep 0.4
  drive click 69 139
  drive click 69 304
  drive click 320 300
  sleep 0.3
  "${@:2}"
  step "$1" 0.6
  drive key 53
  sleep 0.2
  [ "$(windows 1000)" = 0 ] || { drive key 53; sleep 0.2; }
  [ "$(windows 1000)" = 0 ] || { drive key 53; sleep 0.2; }
  [ "$(windows 1000)" = 0 ] || { drive key 53; sleep 0.5; }
  same "overlays after Esc in $1" "$(windows 1000)" 0
}
keys() { for code in "$@"; do drive key "$code"; sleep 0.15; done; }
alike() { same "pixels between $1 and $2" "$(drive differ "$out/$1.png" "$out/$2.png" 310 290 185 60)" 0; }
unlike() { within "pixels between $1 and $2" "$(drive differ "$out/$1.png" "$out/$2.png" 310 290 185 60)" 20 11100; }

write empty true
write accent-typed drive type "é"
unlike accent-typed empty
accent() { drive key 14 option; step accent-marked 0.3; drive key 14; }
write accent-keys accent
alike accent-keys accent-typed

write chinese-typed drive type "你好"
write latin-typed drive type "nihao!"
drive layout com.apple.inputmethod.SCIM com.apple.inputmethod.SCIM.ITABC
# macOS shows the new input method in a small window for a moment, and a click would pick that window.
sleep 3
# The list of choices has to be above the overlay's level of 1000.
chinese() { keys 45 34 4 0 31; step chinese-choices 1; same "lists of choices" "$(windows 1002)" 1; keys 49; }
write chinese-keys chinese
alike chinese-keys chinese-typed
unlike chinese-choices empty
confirm() { keys 45 34 4 0 31 36; sleep 0.3; drive type "!"; }
write latin-confirmed confirm
alike latin-confirmed latin-typed
drive layout US

# The arrow keys move the caret.
write moved-typed drive type "abcd"
moved() { drive type "bd"; keys 123 123; drive type "a"; keys 124; drive type "c"; keys 124; }
write moved-keys moved
alike moved-keys moved-typed

# Shift with the arrow keys selects, and what is typed replaces it.
replaced() { drive type "abxx"; drive key 123 shift; drive key 123 shift; drive type "cd"; }
write replaced replaced
alike replaced moved-typed

# Esc ends the text, and Cmd+C copies the picture.
pbcopy < /dev/null
drive key 19 cmd shift
drive await
drive click 300 270
sleep 0.4
drive click 69 139
drive click 69 304
drive click 320 300
sleep 0.3
drive type "é"
drive key 53
drive key 8 cmd
sleep 1
drive board "$out/copied.png"
pixels "the text in the copied picture" "$out/copied.png" 215 175 60 40 255 81 64 60 20 400
finish
