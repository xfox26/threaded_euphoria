#!/bin/bash
EUDIR=$(realpath $(dirname $0))
CONFIG=$EUDIR/bin/eu.cfg

#defarch
UNAME_M="$(uname -m)"
if [ "$UNAME_M" = "i686" ] || [ "$UNAME_M" = "i386" ]; then DEFARCH="X86"; fi
if [ "$UNAME_M" = "x86_64" ]; then DEFARCH="X86_64"; fi
if [ "$UNAME_M" = "aarch64" ] || [ "$UNAME_M" = "arm64" ]; then DEFARCH="ARM64"; fi
if [[ "$UNAME_M" == arm* ]]; then DEFARCH="ARM"; fi

#setarch32
if [ "$1" = "X86" ] || [ "$1" = "X86_64" ] || [ "$1" = "ARM" ] || [ "$1" = "ARM64" ]; then
  ARCH=$1
#default
elif [ "$1" = "" ]; then
  ARCH=$DEFARCH
#badarch
else
  echo Invalid arch "$1"
  exit 1
fi

#makecfg
mkdir -p $EUDIR/bin
echo Writing contents to: $CONFIG
echo [all] > $CONFIG
echo -eudir $EUDIR >> $CONFIG
echo -i $EUDIR/include >> $CONFIG
echo [translate] >> $CONFIG
echo -arch $ARCH >> $CONFIG
echo -gcc >> $CONFIG
echo -com $EUDIR >> $CONFIG
echo -con >> $CONFIG
echo -lib-pic $EUDIR/bin/euso.a >> $CONFIG
echo -lib $EUDIR/bin/eu.a >> $CONFIG
echo [bind] >> $CONFIG
echo -eub $EUDIR/bin/eub >> $CONFIG
cat $CONFIG
if [ -t 0 ]; then
  read -p "Press any key to continue . . ."
fi
