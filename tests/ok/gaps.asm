; addresses set more than once: the room between is zeros
        * = $8000
        .byte 1
        * = $8004
        .byte 2
        *=$8008
        .byte 3
        .fill 4
        .byte 4
        * = * + 3
        .byte 5
        .fill 5
        * = $9000
