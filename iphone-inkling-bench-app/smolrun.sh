#!/bin/bash
# smol-metal on the phone. Args: build-dir then arms "tag cacheMB ioThreads ubatch mlock".
D=00008120-000955893AE2201E; S=/private/tmp/claude-501/s/966746826936/scratchpad/phone-bonsai; BD=$1; shift
[ -n "$BD" ] && { xcrun devicectl device install app --device $D $S/$BD/Build/Products/Release-iphoneos/InklingProbe.app --quiet --timeout 120 || exit 1; }
for arm in "$@"; do set -- $arm; tag=$1
  xcrun devicectl device process launch --device $D --terminate-existing --console --environment-variables "{\"INKLING_PROBE\":\"1\",\"INKLING_SPEED\":\"1\",\"INKLING_SMOL\":\"1\",\"INKLING_SMOL_CACHE\":\"$2\",\"INKLING_SMOL_IO\":\"$3\",\"INKLING_SMOL_UB\":\"$4\",\"INKLING_SMOL_MLOCK\":\"$5\",\"INKLING_TOKENS\":\"${TOK:-48}\",\"INKLING_TAG\":\"$tag\"$( [ -n "$6" ] && echo "$6" | tr ',' '\n' | sed -E 's/^([^=]+)=(.*)$/,"\1":"\2"/' | tr -d '\n' )}" --timeout 1500 com.techmore.lfm3quality > $S/console-$tag.log 2>&1 &
  lp=$!; t0=$(date +%s)
  until xcrun devicectl device copy from --device $D --domain-type appDataContainer --domain-identifier com.techmore.lfm3quality --source Documents/bonsai-speed-$tag.jsonl --destination $S/speed-$tag.jsonl --quiet --timeout 30 >/dev/null 2>&1 && grep -q '"event":"end"' $S/speed-$tag.jsonl; do
    sleep 10; kill -0 $lp 2>/dev/null || { sleep 5; break; }; [ $(( $(date +%s)-t0 )) -gt 1500 ] && { echo "timeout $tag"; break; }
  done
  kill $lp 2>/dev/null; wait $lp 2>/dev/null
  xcrun devicectl device copy from --device $D --domain-type appDataContainer --domain-identifier com.techmore.lfm3quality --source Documents/bonsai-speed-$tag.jsonl --destination $S/speed-$tag.jsonl --quiet --timeout 30 >/dev/null 2>&1 || echo "no receipt $tag"
  echo "== $tag console:"; grep -E "ink|prof|smol|error|fail|Terminat|jetsam|crash" $S/console-$tag.log | grep -v "^load\|^print_info\|^llama" | tail -40
  [ -f $S/speed-$tag.jsonl ] && python3 - "$S/speed-$tag.jsonl" <<'PY'
import json,sys
for x in map(json.loads,open(sys.argv[1])):
    if x['event'] in ('runStart','loaded','prefill','result','end'):
        keep={k:v for k,v in x.items() if k not in ('pid','sinceLaunch')}
        if 'text' in keep: keep['text']=keep['text'][:70]
        print(json.dumps(keep)[:800])
PY
done
