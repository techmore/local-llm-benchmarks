#!/bin/bash
# A/B on the phone: baseline, dense pinned, dense pinned + expert cache, baseline again.
D=00008120-000955893AE2201E; S=/private/tmp/claude-501/s/966746826936/scratchpad/phone-bonsai
xcrun devicectl device install app --device $D $S/build/Build/Products/Release-iphoneos/InklingProbe.app --quiet --timeout 120 || exit 1
for arm in "base 0 0" "pin 1 0" "cache1024 1 1024" "base2 0 0"; do set -- $arm; tag=$1
  xcrun devicectl device process launch --device $D --terminate-existing --environment-variables "{\"INKLING_PROBE\":\"1\",\"INKLING_SPEED\":\"1\",\"INKLING_THREADS\":\"4\",\"INKLING_BATCH\":\"32\",\"INKLING_TOKENS\":\"48\",\"INKLING_PIN\":\"$2\",\"INKLING_CACHE_MB\":\"$3\",\"INKLING_TAG\":\"$tag\"}" --quiet --timeout 45 com.techmore.lfm3quality >/dev/null || echo "launch failed $tag"
  t0=$(date +%s)
  until xcrun devicectl device copy from --device $D --domain-type appDataContainer --domain-identifier com.techmore.lfm3quality --source Documents/bonsai-speed-$tag.jsonl --destination $S/speed-$tag.jsonl --quiet --timeout 30 >/dev/null 2>&1 && grep -q '"event":"end"' $S/speed-$tag.jsonl; do
    sleep 15; if [ $(( $(date +%s)-t0 )) -gt 1500 ]; then echo "timeout $tag"; break; fi
    if ! xcrun devicectl device info processes --device $D 2>/dev/null | grep -q InklingProbe; then sleep 20; xcrun devicectl device copy from --device $D --domain-type appDataContainer --domain-identifier com.techmore.lfm3quality --source Documents/bonsai-speed-$tag.jsonl --destination $S/speed-$tag.jsonl --quiet --timeout 30 >/dev/null 2>&1; grep -q '"event":"end"' $S/speed-$tag.jsonl || { echo "app exited without end: $tag"; }; break; fi
  done
  python3 - "$S/speed-$tag.jsonl" <<'PY'
import json,sys
r=[json.loads(l) for l in open(sys.argv[1])]
for x in r:
    if x['event'] in ('runStart','prefill','result','end','nativeError'):
        keep={k:v for k,v in x.items() if k not in ('pid','sinceLaunch')}
        if 'text' in keep: keep['text']=keep['text'][:60]
        print(sys.argv[1].split('/')[-1], json.dumps(keep)[:700])
PY
done
