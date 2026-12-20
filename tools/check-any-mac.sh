#!/bin/bash
# check-any-mac.sh: read-only check of any used MacBook before buying.
#
# Run on the seller's Mac. By default it asks nothing and just reports:
#   bash check-any-mac.sh
# To compare against the listing, pass the claims (anything left out is shown, not judged):
#   bash check-any-mac.sh --type pro --size 16 --chip "M1 Pro" --ram 32 --ssd 512 --bh 98 --cc 100
# Other options: --ask (type the claims in when it starts)  --admin (company check, needs password)
#                --no-open (no test page)
# Changes nothing on the Mac.

WANT_TYPE=""; WANT_SIZE=""; WANT_CHIP=""; WANT_RAM_GB=""; WANT_SSD_GB=""; WANT_BH=""; WANT_CC=""
NO_OPEN=0; NO_ADMIN=1; NO_ASK=1
while [ $# -gt 0 ]; do
  case "$1" in
    --type) WANT_TYPE="$2"; shift;;
    --size) WANT_SIZE="$2"; shift;;
    --chip) WANT_CHIP="$2"; shift;;
    --ram)  WANT_RAM_GB="$2"; shift;;
    --ssd)  WANT_SSD_GB="$2"; shift;;
    --bh)   WANT_BH="$2"; shift;;
    --cc)   WANT_CC="$2"; shift;;
    --no-open) NO_OPEN=1;;
    --ask) NO_ASK=0;;
    --admin) NO_ADMIN=0;;
    --yes|--no-admin) ;;   # old options, now the default
    -h|--help) sed -n '2,10p' "$0" 2>/dev/null || echo "See the top of the script for options"; exit 0;;
  esac
  shift
done

if [ -t 1 ]; then R=$'\e[31m'; G=$'\e[32m'; Y=$'\e[33m'; B=$'\e[1m'; D=$'\e[2m'; N=$'\e[0m'; else R= G= Y= B= D= N=; fi
REPORT="/tmp/mac-check-$(date +%Y%m%d-%H%M).txt"; : > "$REPORT"
P=0; W=0; F=0

line(){ printf "  %s%-4s%s  %-20s %s\n" "$1" "$2" "$N" "$3" "$4"; printf "  %-4s  %-20s %s\n" "$2" "$3" "$4" >> "$REPORT"; }
pass(){ line "$G" PASS "$1" "$2"; P=$((P+1)); }
warn(){ line "$Y" WARN "$1" "$2"; W=$((W+1)); }
fail(){ line "$R" FAIL "$1" "$2"; F=$((F+1)); }
info(){ line "$D" "--" "$1" "$2"; }
hdr(){ printf "\n%s%s%s\n" "$B" "$1" "$N"; printf "\n%s\n" "$1" >> "$REPORT"; }
get(){ printf '%s\n' "$1" | awk -F': ' -v k="$2" '{sub(/^[ \t]+/,"",$1)} $1==k {print $2; exit}'; }
num(){ printf '%s' "$1" | tr -cd '0-9.'; }
lower(){ printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
ask(){ # ask VAR "question" "example"
  local cur; eval "cur=\${$1}"
  [ -n "$cur" ] && return
  printf "  %-34s %s" "$2" "${D}(e.g. $3, Enter to skip)${N} "
  read -r cur; eval "$1=\$cur"
}

printf "%sUsed MacBook check%s  %s\n" "$B" "$N" "$(date '+%Y-%m-%d %H:%M')"

# ---------------- What the seller claims ----------------
if [ "$NO_ASK" = 0 ] && [ -t 0 ]; then
  echo "What does the listing claim? Press Enter to skip any line."
  ask WANT_TYPE   "Air or Pro?"                "pro"
  ask WANT_SIZE   "Screen size (inch)?"        "16"
  ask WANT_CHIP   "Chip?"                      "M1 Pro, M2, i7"
  ask WANT_RAM_GB "RAM (GB)?"                  "32"
  ask WANT_SSD_GB "Storage (GB, 1TB = 1000)?"  "512"
  ask WANT_BH     "Battery health (%)?"        "98"
  ask WANT_CC     "Cycle count?"               "100"
fi
WANT_RAM_GB=$(num "$WANT_RAM_GB"); WANT_SSD_GB=$(num "$WANT_SSD_GB"); WANT_SIZE=$(num "$WANT_SIZE")
WANT_BH=$(num "$WANT_BH"); WANT_BH=${WANT_BH%%.*}; WANT_CC=$(num "$WANT_CC"); WANT_CC=${WANT_CC%%.*}
case "$WANT_SSD_GB" in 1|2|4|8) WANT_SSD_GB=$((WANT_SSD_GB * 1000));; esac   # typed "1" for 1 TB
CHIP_IN=$(printf '%s' "$WANT_CHIP" | sed 's/^[Aa]pple //')
CLAIM="${WANT_TYPE:+MacBook $WANT_TYPE }${WANT_SIZE:+$WANT_SIZE\" }${CHIP_IN:+$CHIP_IN }${WANT_RAM_GB:+${WANT_RAM_GB}GB }${WANT_SSD_GB:+${WANT_SSD_GB}GB }${WANT_BH:+BH $WANT_BH% }${WANT_CC:+CC $WANT_CC}"
echo "Claimed: ${CLAIM:-nothing entered, showing values only}" | tee -a "$REPORT"
echo "Reading hardware (takes ~15s)..."

HW=$(system_profiler SPHardwareDataType 2>/dev/null)
PWR=$(system_profiler SPPowerDataType 2>/dev/null)
DISP=$(system_profiler SPDisplaysDataType 2>/dev/null)
IOB=$(ioreg -rn AppleSmartBattery 2>/dev/null)

# Built-in display resolution, and the screen size it means
RES=$(printf '%s\n' "$DISP" | awk '
  /^        [^ ].*:$/ { if (bi && res!="") { print res; done=1; exit } res=""; bi=0; next }
  /Resolution:/ && res=="" { sub(/.*Resolution: /,""); res=$0 }
  /Built-in|Internal/ { bi=1 }
  END { if (!done && bi && res!="") print res }')
case "$RES" in
  *"3456 x 2234"*) SIZE=16.2;;  *"3024 x 1964"*) SIZE=14.2;;
  *"2880 x 1864"*) SIZE=15.3;;  *"2560 x 1664"*) SIZE=13.6;;
  *"3072 x 1920"*) SIZE=16;;    *"2880 x 1800"*) SIZE=15.4;;
  *"2560 x 1600"*) SIZE=13.3;;  *"2304 x 1440"*) SIZE=12;;
  *"1440 x 900"*)  SIZE=13.3;;  *"1366 x 768"*)  SIZE=11.6;;
  *) SIZE="";;
esac

# ---------------- Identity & spec ----------------
hdr "1. Model and spec"
MODEL=$(get "$HW" "Model Name"); MID=$(get "$HW" "Model Identifier"); MNUM=$(get "$HW" "Model Number")
CHIP=$(get "$HW" "Chip"); [ -z "$CHIP" ] && CHIP=$(get "$HW" "Processor Name")
MEM=$(get "$HW" "Memory"); CORES=$(get "$HW" "Total Number of Cores")
SERIAL=$(get "$HW" "Serial Number (system)")
BYTES=$(diskutil info disk0 2>/dev/null | awk -F'[()]' '/Disk Size/{print $2; exit}' | awk '{print $1}')
GB=""; [ -n "$BYTES" ] && GB=$(awk -v b="$BYTES" 'BEGIN{printf "%.0f", b/1e9}')
CHIP_S=$(printf '%s' "$CHIP" | sed 's/^Apple //')
printf "  %sDetected: %s %s\" %s, %s, %s GB SSD%s\n" "$B" "$MODEL" "${SIZE:-?}" "$CHIP_S" "$MEM" "${GB:-?}" "$N"
echo "  Detected: $MODEL ${SIZE:-?}\" $CHIP_S, $MEM, ${GB:-?} GB SSD" >> "$REPORT"
info "Model ID" "$MID ($MNUM). Search this ID to see the exact model and year"

if [ -n "$WANT_TYPE" ]; then
  case "$(lower "$MODEL")" in
    *"$(lower "$WANT_TYPE")"*) pass "Type" "$MODEL";;
    *) fail "Type" "$MODEL (claimed MacBook $WANT_TYPE)";;
  esac
fi
if [ -n "$WANT_SIZE" ]; then
  if [ -z "$SIZE" ]; then warn "Screen size" "can't tell from resolution ${RES:-unknown}"
  elif [ "${SIZE%%.*}" = "${WANT_SIZE%%.*}" ]; then pass "Screen size" "$SIZE\" ($RES)"
  else fail "Screen size" "$SIZE\" (claimed $WANT_SIZE\")"; fi
else info "Screen" "${SIZE:-?}\" ($RES)"; fi
if [ -n "$CHIP_IN" ]; then
  if [ "$(lower "$CHIP_S")" = "$(lower "$CHIP_IN")" ]; then pass "Chip" "$CHIP, CPU $CORES"
  else case "$(lower "$CHIP")" in
    *intel*"$(lower "$CHIP_IN")"*) pass "Chip" "$CHIP";;
    *) fail "Chip" "$CHIP (claimed $CHIP_IN)";;
  esac; fi
else info "Chip" "$CHIP, CPU $CORES"; fi
if [ -n "$WANT_RAM_GB" ]; then
  [ "$(num "$MEM")" = "$WANT_RAM_GB" ] && pass "Memory" "$MEM" || fail "Memory" "$MEM (claimed $WANT_RAM_GB GB)"
else info "Memory" "$MEM"; fi
GPU=$(get "$DISP" "Total Number of Cores"); [ -n "$GPU" ] && info "GPU cores" "$GPU"
info "Serial" "$SERIAL  <- must match the label under the bottom case and the box"

SMART=$(diskutil info disk0 2>/dev/null | awk -F': *' '/SMART Status/{print $2; exit}')
if [ -z "$GB" ]; then warn "SSD size" "could not read"
elif [ -n "$WANT_SSD_GB" ]; then
  OK=$(awk -v g="$GB" -v w="$WANT_SSD_GB" 'BEGIN{print (g>=w*0.9 && g<=w*1.1)}')
  [ "$OK" = 1 ] && pass "SSD size" "$GB GB (a 512 shows ~500, a 1TB ~1000)" || fail "SSD size" "$GB GB (claimed $WANT_SSD_GB)"
else info "SSD size" "$GB GB"; fi
[ "$SMART" = "Verified" ] && pass "SSD SMART" "$SMART" || fail "SSD SMART" "${SMART:-unknown}"
FREE=$(df -H / | awk 'NR==2{print $4" free of "$2}'); info "Disk space" "$FREE"

# ---------------- Battery ----------------
hdr "2. Battery"
CC=$(get "$PWR" "Cycle Count"); COND=$(get "$PWR" "Condition"); MAXC=$(num "$(get "$PWR" "Maximum Capacity")")
DESIGN=$(printf '%s' "$IOB" | grep -oE '"DesignCapacity" ?= ?[0-9]+' | head -1 | grep -oE '[0-9]+$')
RAW=$(printf '%s' "$IOB" | grep -oE '"AppleRawMaxCapacity" ?= ?[0-9]+' | head -1 | grep -oE '[0-9]+$')
RAWPCT=""
if [ -n "$DESIGN" ] && [ -n "$RAW" ] && [ "$DESIGN" -gt 0 ]; then
  RAWPCT=$(awk -v r="$RAW" -v d="$DESIGN" 'BEGIN{printf "%.1f", r*100/d}')
fi
[ -z "$MAXC" ] && [ -n "$RAWPCT" ] && MAXC=${RAWPCT%%.*}   # older macOS has no Maximum Capacity line

if [ -z "$CC" ]; then warn "Cycle count" "not reported"
elif [ -n "$WANT_CC" ]; then
  if   [ "$CC" -le "$WANT_CC" ];        then pass "Cycle count" "$CC (claimed $WANT_CC)"
  elif [ "$CC" -le $((WANT_CC + 20)) ]; then warn "Cycle count" "$CC (claimed $WANT_CC)"
  else                                       fail "Cycle count" "$CC (claimed $WANT_CC)"; fi
else
  if   [ "$CC" -lt 500 ];  then info "Cycle count" "$CC (Apple rates these batteries for 1000)"
  elif [ "$CC" -lt 1000 ]; then warn "Cycle count" "$CC of 1000 rated, battery is well used"
  else                          fail "Cycle count" "$CC, past the 1000 rated cycles"; fi
fi

if [ -n "$MAXC" ]; then
  if [ -n "$WANT_BH" ]; then
    if   [ "$MAXC" -ge "$WANT_BH" ];       then pass "Health (macOS)" "$MAXC% (claimed $WANT_BH%)"
    elif [ "$MAXC" -ge $((WANT_BH - 2)) ]; then warn "Health (macOS)" "$MAXC% (claimed $WANT_BH%)"
    else                                        fail "Health (macOS)" "$MAXC% (claimed $WANT_BH%)"; fi
  else
    [ "$MAXC" -ge 80 ] && info "Health (macOS)" "$MAXC%" || warn "Health (macOS)" "$MAXC%, under 80% means a replacement is due"
  fi
fi
if [ -n "$RAWPCT" ]; then
  info "Health (raw)" "$RAWPCT%  ($RAW / $DESIGN mAh). macOS rounds up; this is the true figure"
  if [ -n "$WANT_BH" ]; then
    BIG=$(awk -v r="$RAWPCT" -v w="$WANT_BH" 'BEGIN{print (r < w-5)}')
    [ "$BIG" = 1 ] && warn "Raw vs claim" "raw is >5 points under the claimed $WANT_BH%"
  fi
fi
case "$COND" in Normal|"") [ -n "$COND" ] && pass "Condition" "$COND" || warn "Condition" "not reported";; *) fail "Condition" "$COND";; esac
BMAKER=$(printf '%s' "$IOB" | grep -oE '"Manufacturer" ?= ?"[^"]*"' | head -1 | sed -E 's/.*= ?"(.*)"/\1/')
BCHIP=$(printf '%s' "$IOB" | grep -oE '"DeviceName" ?= ?"[^"]*"' | head -1 | sed -E 's/.*= ?"(.*)"/\1/')
if [ -z "$BMAKER$BCHIP" ]; then warn "Battery identity" "battery reports no maker or chip, common on cheap replacements"
else info "Battery identity" "${BMAKER:-no maker} / ${BCHIP:-no chip}. Hint only: a blank or odd value can mean a non-Apple battery"; fi
WATT=$(get "$PWR" "Wattage (W)")
[ -n "$WATT" ] && info "Charger" "${WATT}W connected. Check it's the wattage the model ships with" || info "Charger" "none connected: plug it in and rerun to check it"

# ---------------- Locks & ownership ----------------
hdr "3. Locks and ownership (most important)"
AL=$(get "$HW" "Activation Lock Status")
case "$AL" in
  Disabled) pass "Activation Lock" "Disabled";;
  Enabled)  fail "Activation Lock" "ENABLED: seller must sign out of iCloud / Find My before paying";;
  *)        warn "Activation Lock" "not reported (older Mac). Check Find My is off in System Settings > Apple ID";;
esac
ENR=$(profiles status -type enrollment 2>/dev/null)
DEP=$(get "$ENR" "Enrolled via DEP"); MDM=$(get "$ENR" "MDM enrollment")
case "$DEP$MDM" in
  NoNo) pass "MDM / company" "not enrolled";;
  "")   warn "MDM / company" "could not read";;
  *)    fail "MDM / company" "DEP: $DEP, MDM: $MDM. Company-owned Mac, don't buy";;
esac
SIP=$(csrutil status 2>/dev/null | grep -o 'enabled\|disabled' | head -1)
[ "$SIP" = enabled ] && pass "SIP" "enabled" || warn "SIP" "${SIP:-unknown} (someone tinkered with security)"
info "FileVault" "$(fdesetup status 2>/dev/null | head -1)"
case "$CHIP" in *Intel*) info "Firmware lock" "Intel Mac: hold Option at startup; a padlock means a firmware password is set";; esac

# ---------------- Stability & radios ----------------
hdr "4. Stability and parts"
PANICS=$(find /Library/Logs/DiagnosticReports -iname '*panic*' 2>/dev/null | wc -l | tr -d ' ')
[ "$PANICS" -eq 0 ] && pass "Kernel panics" "none logged" || warn "Kernel panics" "$PANICS panic logs in /Library/Logs/DiagnosticReports"
info "macOS" "$(sw_vers -productVersion) (build $(sw_vers -buildVersion))"
info "Uptime" "$(uptime | sed 's/.*up \([^,]*\),.*/\1/')"
WIFI=$(networksetup -listallhardwareports 2>/dev/null | grep -c "Wi-Fi")
[ "$WIFI" -gt 0 ] && pass "Wi-Fi" "hardware present" || fail "Wi-Fi" "no Wi-Fi hardware found"
BT=$(system_profiler SPBluetoothDataType 2>/dev/null | grep -m1 -E "Chipset|Address")
[ -n "$BT" ] && pass "Bluetooth" "present" || fail "Bluetooth" "not found"
CAM=$(system_profiler SPCameraDataType 2>/dev/null | grep -c "Model ID")
[ "$CAM" -gt 0 ] && pass "Camera" "detected" || fail "Camera" "not detected"

# ---------------- Optional admin ----------------
if [ "$NO_ADMIN" = 0 ] && [ -t 0 ]; then
  hdr "5. Admin check (optional)"
  printf "  Check if Apple has this Mac assigned to a company (needs the seller's password)? [y/N] "
  read -r ans
  if [ "$ans" = y ] || [ "$ans" = Y ]; then
    OUT=$(sudo profiles show -type enrollment 2>&1)
    if printf '%s' "$OUT" | grep -qi "not DEP enabled\|No Device Enrollment\|Error fetching"; then
      pass "Company assignment" "not assigned to any organization"
    elif printf '%s' "$OUT" | grep -qi "OrganizationName\|ConfigurationURL"; then
      fail "Company assignment" "assigned: $(printf '%s' "$OUT" | grep -i -m1 OrganizationName | sed 's/^ *//')"
    else
      warn "Company assignment" "unclear: $(printf '%s' "$OUT" | head -1)"
    fi
  else info "Company assignment" "skipped"; fi
fi

# ---------------- Summary ----------------
hdr "Result"
printf "  %s%d pass%s  %s%d warn%s  %s%d fail%s\n" "$G" "$P" "$N" "$Y" "$W" "$N" "$R" "$F" "$N"
echo "  $P pass, $W warn, $F fail" >> "$REPORT"
if   [ "$F" -gt 0 ]; then printf "  %sDon't pay yet. Sort out every FAIL first.%s\n" "$R" "$N"
elif [ "$W" -gt 0 ]; then printf "  %sReasonable, but ask about each WARN (or use it to negotiate).%s\n" "$Y" "$N"
else printf "  %sHardware matches the listing. Now do the hands-on tests.%s\n" "$G" "$N"; fi

cat <<EOF | tee -a "$REPORT"

Hands-on checklist (the test page opens in your browser):
  [ ] Dead pixels / backlight bleed : test page > Screen, cycle the colors in a dim room
  [ ] Every key + trackpad click     : test page > Keyboard (hold fn for F1-F12)
  [ ] Speakers left/right, no buzz   : test page > Speakers, full volume
  [ ] Microphone                     : test page > Mic (or Voice Memos)
  [ ] Camera                         : open Photo Booth
  [ ] Every port + MagSafe           : plug the charger into each one and watch it charge
  [ ] HDMI + SD slot                 : if the model has them and you have a cable or card
  [ ] Body: dents, bent lid, screen coating wear, hinge wobble, missing screws
  [ ] Serial ${SERIAL} on checkcoverage.apple.com matches the label under the case
  [ ] Original parts: System Settings > General > About. If macOS lists a part as unknown
      or non-genuine (battery, display), it says so there. Ask for repair receipts too
  [ ] Before paying: seller signs out of iCloud, then erases the Mac
      (System Settings > General > Transfer or Reset > Erase All Content and Settings)

Report saved: $REPORT
EOF

# ---------------- Interactive test page ----------------
if [ "$NO_OPEN" = 0 ]; then
PAGE="/tmp/mac-test-page.html"
cat > "$PAGE" <<'HTML'
<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>Mac hands-on test</title>
<style>
body{font:15px -apple-system,system-ui,sans-serif;margin:0;background:#f4f4f2;color:#1b1b1b}
header{display:flex;gap:8px;padding:14px 20px;background:#fff;border-bottom:1px solid #ddd;position:sticky;top:0}
header button{font:inherit;padding:8px 14px;border:1px solid #ccc;border-radius:8px;background:#fff;cursor:pointer}
header button.on{background:#1b1b1b;color:#fff;border-color:#1b1b1b}
section{display:none;padding:24px 20px;max-width:1000px}section.on{display:block}
h2{margin:0 0 6px;font-size:20px}p{margin:0 0 16px;color:#555;max-width:60ch}
.kb{display:flex;flex-direction:column;gap:6px}.row{display:flex;gap:6px}
.k{flex:1 0 0;min-width:0;height:44px;border:1px solid #ccc;border-radius:6px;background:#fff;display:flex;align-items:center;justify-content:center;font-size:12px;user-select:none}
.k.w15{flex-grow:1.5}.k.w2{flex-grow:2}.k.w25{flex-grow:2.4}.k.sp{flex-grow:6}
.k.hit{background:#2f8a4a;color:#fff;border-color:#2f8a4a}
.count{margin-top:14px;font-weight:600}
.big{font:inherit;padding:12px 20px;margin:0 8px 8px 0;border-radius:8px;border:1px solid #bbb;background:#fff;cursor:pointer}
#meter{height:22px;background:#ddd;border-radius:11px;overflow:hidden;max-width:500px}#bar{height:100%;width:0;background:#2f8a4a;transition:width .05s}
#pad{height:200px;border:2px dashed #bbb;border-radius:10px;display:flex;align-items:center;justify-content:center;margin-top:16px;color:#777}
#full{position:fixed;inset:0;display:none;cursor:none;z-index:9}
</style></head><body>
<header><button data-t="screen" class="on">Screen</button><button data-t="keys">Keyboard</button><button data-t="audio">Speakers</button><button data-t="mic">Mic</button></header>

<section id="screen" class="on"><h2>Dead pixels and backlight</h2>
<p>Click Start. The screen goes full screen in one solid color. Click or press Space for the next color, Esc to stop. Look for dots that stay lit or dark, and for light leaking at the edges on black. Dim the room for the black test.</p>
<button class="big" id="startScreen">Start</button></section>

<section id="keys"><h2>Keyboard and trackpad</h2>
<p>Press every key once. It turns green when it registers. Hold fn for F1–F12. Don't press Cmd+Q or Cmd+W, they close the browser.</p>
<div class="kb" id="kb"></div><div class="count" id="kc"></div>
<div id="pad">Click, right-click (two fingers), and scroll here</div></section>

<section id="audio"><h2>Speakers</h2>
<p>Turn the volume up. Each button plays a tone from one side. Listen for rattling or buzzing on the sweep.</p>
<button class="big" data-pan="-1">Left</button><button class="big" data-pan="1">Right</button><button class="big" data-pan="0">Both</button><button class="big" id="sweep">Bass sweep</button></section>

<section id="mic"><h2>Microphone</h2>
<p>Click Start, allow microphone access, then talk. The bar should move. If the browser blocks it here, test with Voice Memos instead.</p>
<button class="big" id="startMic">Start</button><div id="meter"><div id="bar"></div></div><p id="micmsg"></p></section>

<div id="full"></div>
<script>
document.querySelectorAll('header button').forEach(b=>b.onclick=()=>{
  document.querySelectorAll('header button,section').forEach(e=>e.classList.remove('on'));
  b.classList.add('on');document.getElementById(b.dataset.t).classList.add('on');});

// Screen
const colors=['#000','#fff','#f00','#0f0','#00f','#808080'];let ci=0;const full=document.getElementById('full');
function next(){ci++;if(ci>=colors.length){stopScreen();return}full.style.background=colors[ci]}
function stopScreen(){full.style.display='none';if(document.fullscreenElement)document.exitFullscreen()}
document.getElementById('startScreen').onclick=()=>{ci=0;full.style.background=colors[0];full.style.display='block';document.documentElement.requestFullscreen?.()};
full.onclick=next;
document.addEventListener('fullscreenchange',()=>{if(!document.fullscreenElement)full.style.display='none'});

// Keyboard
const L=(a)=>a.split(' ');
const rows=[L('Escape F1 F2 F3 F4 F5 F6 F7 F8 F9 F10 F11 F12'),
 L('Backquote Digit1 Digit2 Digit3 Digit4 Digit5 Digit6 Digit7 Digit8 Digit9 Digit0 Minus Equal Backspace'),
 L('Tab KeyQ KeyW KeyE KeyR KeyT KeyY KeyU KeyI KeyO KeyP BracketLeft BracketRight Backslash'),
 L('CapsLock KeyA KeyS KeyD KeyF KeyG KeyH KeyJ KeyK KeyL Semicolon Quote Enter'),
 L('ShiftLeft KeyZ KeyX KeyC KeyV KeyB KeyN KeyM Comma Period Slash ShiftRight'),
 L('ControlLeft AltLeft MetaLeft Space MetaRight AltRight ArrowLeft ArrowUp ArrowDown ArrowRight')];
const name={Escape:'esc',Backquote:'`',Minus:'-',Equal:'=',Backspace:'delete',Tab:'tab',BracketLeft:'[',BracketRight:']',Backslash:'\\',CapsLock:'caps',Semicolon:';',Quote:"'",Enter:'return',ShiftLeft:'shift',ShiftRight:'shift',Comma:',',Period:'.',Slash:'/',ControlLeft:'control',AltLeft:'option',AltRight:'option',MetaLeft:'cmd',MetaRight:'cmd',Space:'space',ArrowLeft:'←',ArrowUp:'↑',ArrowDown:'↓',ArrowRight:'→'};
const wide={Backspace:'w15',Tab:'w15',CapsLock:'w2',Enter:'w2',ShiftLeft:'w25',ShiftRight:'w25',MetaLeft:'w15',MetaRight:'w15',Space:'sp'};
const kb=document.getElementById('kb'),kc=document.getElementById('kc');let total=0;const seen=new Set();
rows.forEach(r=>{const d=document.createElement('div');d.className='row';r.forEach(c=>{const k=document.createElement('div');
 k.className='k '+(wide[c]||'');k.id='k-'+c;k.textContent=name[c]||c.replace(/^Key|^Digit/,'');d.appendChild(k);total++});kb.appendChild(d)});
const upd=()=>kc.textContent=seen.size+' of '+total+' keys work'+(seen.size===total?' ✓':'');upd();
document.addEventListener('keydown',e=>{
  if(!document.getElementById('keys').classList.contains('on')){if(full.style.display==='block'&&e.code==='Space'){e.preventDefault();next()}return}
  if(!e.metaKey)e.preventDefault();const k=document.getElementById('k-'+e.code);if(k){k.classList.add('hit');seen.add(e.code);upd()}});
const pad=document.getElementById('pad');
pad.onclick=()=>pad.textContent='Left click works';pad.oncontextmenu=e=>{e.preventDefault();pad.textContent='Right click works'};
pad.onwheel=e=>{e.preventDefault();pad.textContent='Scrolling works'};

// Speakers
let ac;const ctx=()=>ac||(ac=new AudioContext());
document.querySelectorAll('[data-pan]').forEach(b=>b.onclick=()=>{const a=ctx(),o=a.createOscillator(),g=a.createGain(),p=a.createStereoPanner();
 p.pan.value=+b.dataset.pan;o.frequency.value=440;g.gain.setValueAtTime(.3,a.currentTime);g.gain.exponentialRampToValueAtTime(.001,a.currentTime+1.2);
 o.connect(g).connect(p).connect(a.destination);o.start();o.stop(a.currentTime+1.2)});
document.getElementById('sweep').onclick=()=>{const a=ctx(),o=a.createOscillator(),g=a.createGain();o.frequency.setValueAtTime(40,a.currentTime);
 o.frequency.exponentialRampToValueAtTime(400,a.currentTime+5);g.gain.value=.4;o.connect(g).connect(a.destination);o.start();o.stop(a.currentTime+5)};

// Mic
document.getElementById('startMic').onclick=async()=>{try{const s=await navigator.mediaDevices.getUserMedia({audio:true});const a=ctx(),an=a.createAnalyser();
 a.createMediaStreamSource(s).connect(an);const buf=new Uint8Array(an.fftSize);const bar=document.getElementById('bar');
 (function loop(){an.getByteTimeDomainData(buf);let m=0;for(const v of buf)m=Math.max(m,Math.abs(v-128));bar.style.width=Math.min(100,m/64*100)+'%';requestAnimationFrame(loop)})();
 document.getElementById('micmsg').textContent='Listening. Talk and watch the bar.';}
 catch(e){document.getElementById('micmsg').textContent='Blocked here ('+e.name+'). Use Voice Memos instead.'}};
</script></body></html>
HTML
open "$PAGE"
fi

