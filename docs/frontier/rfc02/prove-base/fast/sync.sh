#!/bin/bash
# Copies the kernel, the image and the proof of Base's gcd from ../antt/src into specs/, under this crate's names
cd "$(dirname "$0")"; mkdir -p specs; : > specs/Lib.antt; echo '-- Written by sync.sh: the kernel, what rc1 lowers, and the theorem about gcd' > specs/Lib.antt
for f in Words Kernel Image Run Statements Gcd; do
  echo "pub mod $f" >> specs/Lib.antt; sed -E 's/\bbase\.([A-Z])/Rattle.base_gcd.specs.\1/g' ../antt/src/$f.antt > specs/$f.antt
done
