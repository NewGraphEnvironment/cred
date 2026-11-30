# /code-check verdict (#61)

mode: branch
ended: enumeration
rounds: 9
inside-fix: yes
reviewed: 216296ba7bef032a9f82a8db7545a1c9a89d05df
set: the 11 places round 3 enumerated where the hook and crd_aud_upd() each decide something (file-name match, exclude, chapter directory, staged vs working copy, audit path and root, rmd_dir spelling, which index, which old copy, which R and library, test isolation vs vignette, exit status), re-walked in rounds 4 and 5 with none disagreeing; rounds 7 to 9 checked each prose sentence the late round-1 findings changed, the last one cut to a pointer to ?crd_aud_upd
