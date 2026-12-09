"""Transfer the pinned GGUF to the running chunk fixture, resuming verified blocks."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
import time

def stage(device, gguf, bundle):
    spec=json.loads(Path(__file__).with_name("Resources").joinpath("inkling-chunks.json").read_text())
    if gguf.stat().st_size != spec["bytes"]:
        raise SystemExit("GGUF size does not match the pinned checkpoint.")
    scope=["--device",device,"--domain-type","appDataContainer","--domain-identifier",bundle]
    def copy(direction, source, destination):
        cmd=["xcrun","devicectl","device","copy",direction,*scope,"--source",str(source),"--destination",str(destination),"--quiet","--timeout","100"]
        return subprocess.run(cmd,capture_output=True).returncode==0
    with tempfile.TemporaryDirectory() as tmp, gguf.open("rb") as file:
        tmp=Path(tmp)
        def ack(minimum):
            until=time.monotonic()+120
            while time.monotonic()<until:
                if copy("from","Documents/bonsai-transfer.json",tmp/"ack"):
                    state=json.loads((tmp/"ack").read_text())
                    if state["next"]>=minimum:return state["next"]
                time.sleep(1)
            raise RuntimeError("Timed out reading verified transfer position.")
        first=ack(0)
        for i in range(first,len(spec["digests"])):
            if i>first and i%4==0: ack(i-1)
            file.seek(i*spec["chunk"]);block=file.read(spec["chunk"])
            if hashlib.sha256(block).hexdigest()!=spec["digests"][i]:
                raise ValueError("GGUF block checksum mismatch.")
            (tmp/"block").write_bytes(block)
            (tmp/"block").chmod(0o644)
            for _ in range(4):
                if copy("to",tmp/"block",f"Documents/inkling-part-{i:03d}"):break
                if ack(0)>i:break
            else:raise RuntimeError(f"Could not deliver block {i}.")
        ack(len(spec["digests"]))

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--device",required=True)
    parser.add_argument("--bundle",default="com.techmore.lfm3quality")
    parser.add_argument("gguf",type=Path)
    args=parser.parse_args();stage(args.device,args.gguf,args.bundle)
