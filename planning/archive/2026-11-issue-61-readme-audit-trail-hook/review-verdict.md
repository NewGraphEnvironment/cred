# /code-check verdict (#61)

mode: branch
ended: enumeration
rounds: 6
inside-fix: yes
reviewed: c40eeb28ebb91bcc6778f421dd5d9c3c793027fa
set: the 11 places round 3 enumerated where the hook and crd_aud_upd() each decide something (file-name match, exclude, chapter directory, staged vs working copy, audit path and root, rmd_dir spelling, which index, which old copy, which R and library, test isolation vs vignette, exit status), re-walked in rounds 4 and 5 against the code, none disagreeing after round 4's fixes
