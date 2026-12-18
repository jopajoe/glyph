#!/bin/sh
# Кто сейчас пишет микрофон / камеру / экран. Печатает одну строку JSON: {"mic":[...],"cam":[...],"screen":[...]}
pw=$(pw-dump 2>/dev/null)
mic=$(printf '%s' "$pw" | jq -c '[.[] | select(.type=="PipeWire:Interface:Node") | .info
      | select(.props["media.class"]=="Stream/Input/Audio" and (.props["stream.capture.sink"]|not) and .state=="running"
              and ((.props["application.process.binary"] // .props["application.name"] // "") | test("^(qs$|quickshell)"; "i") | not))
      | (.props["application.process.binary"] // .props["application.name"] // .props["node.name"])] | unique' 2>/dev/null)
# камера через PipeWire (v4l2/libcamera узлы) — кроме трансляции экрана xdph
pwcam=$(printf '%s' "$pw" | jq -c '[.[] | select(.type=="PipeWire:Interface:Node") | .info
      | select(.props["media.class"]=="Stream/Input/Video" and .state=="running")
      | {app: (.props["application.name"] // .props["application.process.binary"] // .props["node.name"]), tgt: (.props["target.object"] // "" | tostring)}]' 2>/dev/null)
xdph=$(printf '%s' "$pw" | jq -c '[.[] | select(.type=="PipeWire:Interface:Node") | .info
      | select(.props["media.class"]=="Video/Source" and ((.props["node.name"] // "") | test("xdph|screencast|portal")) and .state=="running")] | length' 2>/dev/null)
# камера напрямую через /dev/video*
cam=$(for d in /dev/video*; do [ -e "$d" ] && fuser "$d" 2>/dev/null; done | tr -s ' ' '\n' | grep -E '^[0-9]+$' | sort -u \
      | while read -r p; do cat /proc/$p/comm 2>/dev/null; done | jq -R . | jq -sc 'unique')
# запись экрана без портала
rec=$(pgrep -x 'wf-recorder|obs|gpu-screen-reco|wl-screenrec' -l 2>/dev/null | awk '{print $2}' | jq -R . | jq -sc 'unique')
jq -nc --argjson mic "${mic:-[]}" --argjson pwcam "${pwcam:-[]}" --argjson xdph "${xdph:-0}" --argjson cam "${cam:-[]}" --argjson rec "${rec:-[]}" '
  {mic: $mic,
   cam: ($cam + (if $xdph > 0 then [] else [$pwcam[].app] end) | unique),
   screen: ($rec + (if $xdph > 0 then [$pwcam[].app] else [] end) | unique)}'
