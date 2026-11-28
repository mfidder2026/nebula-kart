; =============================================================================
; Nebula Kart: settings for Commodore64_Gameserver's framework/c64/net/net.s
; (assembled by the network build for $E000; see netgame.asm)
; =============================================================================

.define NET_LOBBY "NEBULA"              ; the lobby's file name on the disk
NET_PLAYERS = 4                         ; up to four players: slots 0-3 are
                                        ; karts 0-3 (the rest the computer's)
NET_WIC_SEND_EVERY = 2
NET_TAIL = $C000                        ; net_end's last part: the big tables
                                        ; (not needed after a session; the lobby
                                        ; it loads ends below $7000)

; The state checksum (every 64 ticks): the kart table (every kart's z, x,
; lap and speed, the same on every C64 after each tick) and the track
; number with the race state. The zero page holds the local kart's state,
; which differs per C64, so it is left out.
.define NET_CK_START $CEC0, $0092
.define NET_CK_LEN   32,    2
