#!/bin/bash
device_code=$1
case $device_code in
    # Realme devices
    RE5C84L1|RMX3842|RMX3843)
        size=11190403072  # ~11.2GB
        ;;
    # OnePlus devices
    CPH2487|OP5961L1|OnePlus11R)
        size=11190403072  # ~11.2GB (same as 11R)
        ;;
    # Default for Realme 12 Pro
    *) 
        size=11190403072
        ;;
esac
echo $size
