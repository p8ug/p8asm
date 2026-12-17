; .if, blocks and macros that do not fit together
        * = $1000
        .else
        .endif
        .bend
        .pend
        .endm
        .macro
        .if 1
        .else
        .else
        .endif
b1      .block
        .pend
        .bend
        .if later
        .endif
later = 1
        .enc "klingon"
