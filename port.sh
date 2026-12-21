#!/bin/bash

# ColorOS_OxygenOS_port

# For A-B Devices

# Based on Android 16

# Test Base ROM: Realme 12 Pro (realmeUI_16.0.5.700)

# Test Port ROM: OnePlus 11 (ColorOS_16.0.5.701), OnePlus 12(ColorOS_16.0.7.200)

build_user="SUMIT"
build_host="@gtxlegend"

# The base package and porting package are passed as external parameters:

baserom="$1"

portrom="$2"

work_dir=$(pwd)

tools_dir=${work_dir}/bin/$(uname)/$(uname -m)

export PATH=$(pwd)/bin/$(uname)/$(uname -m)/:$(pwd)/otatools/bin/:$PATH

# Import functions

source functions.sh

check unzip aria2c 7z zip java python3 zstd bc xmlstarlet

blue "Initialising submodules"

git submodule update --init

# Can be changed in bin/port_config

port_partition=$(grep "partition_to_port" bin/port_config |cut -d '=' -f 2)

super_list=$(grep "possible_super_list" bin/port_config |cut -d '=' -f 2)
repackext4=$(grep "repack_with_ext4" bin/port_config |cut -d '=' -f 2)
super_extended=$(grep "super_extended" bin/port_config |cut -d '=' -f 2)
pack_method=$(grep "pack_method" bin/port_config | cut -d '=' -f 2)
if [[ ${repackext4} == true ]]; then
pack_type=EXT
else
pack_type=EROFS
fi

# Check whether it is a local package or a link
if [ ! -f "${baserom}" ] && [ "$(echo $baserom |grep http)" != "" ];then

blue "The base file is a link, attempting to download" "Download link detected, start downloading.."

# Extract filename from URL properly
clean_filename=$(basename "${baserom}" | sed 's/\?.*//' | sed 's/#.*//')
baserom_dir=$(dirname "${baserom}")

aria2c -c --max-download-limit=1024M --file-allocation=none -s10 -x10 -j10 -o "${clean_filename}" "${baserom}"

if [ -f "${clean_filename}" ]; then
    baserom="${clean_filename}"
else
    error "Download error" "Download error!"
    exit 1
fi
elif [ -f "${baserom}" ];then

green "Base file: ${baserom}" "BASEROM: ${baserom}"

else
error "Base file parameter error" "BASEROM: Invalid parameter"
exit 1
fi

if [ ! -f "${portrom}" ] && [ "$(echo ${portrom} |grep http)" != "" ];then

blue "The porting package is a link, attempting to download" "Download link detected, start downloading.."

# Store original URL for processing
original_portrom_url="${portrom}"

if [ "$(/usr/bin/echo $portrom | grep downloadCheck)" != "" ];then

blue "downloadCheck link detected! Redirecting..."

portrom=$(curl -Lsv -I --compressed -H "userId: oplus-ota|16002018" -H "User-Agent: okhttp/3.12.12" -H "Accept: */*" -H "Connection: Keep-Alive" "${portrom}" 2>&1 | grep -i "< location:" | awk '{print $3}' | tr -d '\r')

fi

# Extract clean filename from URL
clean_port_filename=$(basename "${portrom}" | sed 's/\?.*//' | sed 's/#.*//' | sed 's/\.zip.*/.zip/')

aria2c -c --max-download-limit=1024M --file-allocation=none -s10 -x10 -j10 -o "${clean_port_filename}" "${portrom}"

if [ -f "${clean_port_filename}" ]; then
    portrom="${clean_port_filename}"
else
    error "Download error" "Download error!"
    exit 1
fi
elif [ -f "${portrom}" ];then

green "Porting package: ${portrom}" "PORTROM: ${portrom}"

else
error "Porting package parameter error" "PORTROM: Invalid parameter"
exit 1
fi

if [ "$(echo $baserom |grep ColorOS_)" != "" ];then

device_code=$(basename $baserom |cut -d '_' -f 2)

else
device_code="RMX3842"

fi

blue "Detecting ROM base package" "Validating BASEROM.."

# Detect the bottom package type
if unzip -l "${baserom}" | grep -q "payload.bin"; then
baserom_type="payload"
oplus_hex_nv_id=$(unzip -p "${baserom}" META-INF/com/android/metadata 2>/dev/null | grep "oplus_hex_nv_id=" | cut -d= -f2)
elif unzip -l "${baserom}" | grep -Eq "br$"; then
baserom_type="br"
oplus_hex_nv_id=$(unzip -p "${baserom}" META-INF/com/android/metadata 2>/dev/null | grep "oplus_hex_nv_id=" | cut -d= -f2)
elif unzip -l "${baserom}" | grep -Eq "\.img$"; then

baserom_type="img"

else
error "payload.bin, br, or img files not found in the base package. Please use the official ROM package and try again."

"payload.bin / *.br / *.img not found, please use official OTA or fastboot package."

exit 1

fi

green "Base package type detected: ${baserom_type}" "Detected base package type: ${baserom_type}"

# Detect porting package type

if unzip -l "${portrom}" | grep -q "payload.bin"; then

portrom_type="payload"

elif unzip -l "${portrom}" | grep -Eq "\.img$"; then

portrom_type="img"

else
error "payload.bin or img file not found in target porting package, please use an official ROM package containing system.img as porting package" \

"payload.bin or *.img not found, please use an official ROM package containing system.img as PORTROM."

exit 1

fi

# Extract version information (only if metadata exists)
if unzip -l "${portrom}" | grep -q "META-INF/com"; then
    version_name=$(unzip -p "${portrom}" META-INF/com/android/metadata 2>/dev/null | grep "version_name=" | cut -d= -f2)
    ota_version=$(unzip -p "${portrom}" META-INF/com/android/metadata 2>/dev/null | grep "ota_version=" | cut -d= -f2)
else
    version_name="$(basename ${portrom%.*})"
    ota_version="V16.0.0"
fi

green "ROM preliminary check passed; type: ${portrom_type}" "ROM validation passed. Type: ${portrom_type}"
[[ -n "${version_name}" ]] && echo "Version Name: ${version_name}"

green "ROM validation passed."

mkdir -p build/baserom/images/

mkdir -p build/portrom/images/

mkdir tmp 
export TMPDIR=$work_dir/tmp/
# ===== Extracting Base Image =====
if [[ ${baserom_type} == 'payload' ]]; then
    blue "Extracting files from BASEROM [payload.bin]"   
    payload_dumper -o build/baserom/images/ "${baserom}"
    green "[payload.bin] extracted."

elif [[ ${baserom_type} == 'br' ]]; then
    blue "Extracting files from BASEROM [*.new.dat.br]"
    unzip -q "${baserom}" -d build/baserom || \
        error "Extracting [new.dat.br] error"
    green "[new.dat.br] extracted."

    blue "Unpacking BASEROM [new.dat.br]"
    # Fixed an issue with filenames containing numbers.
    for file in build/baserom/*; do
        filename=$(basename -- "$file")
        extension="${filename##*.}"
        name="${filename%.*}"

        if [[ $name =~ [0-9] ]]; then
            new_name=$(echo "$name" | sed 's/[0-9]\+\(\.[^0-9]\+\)/\1/g' | sed 's/\.\./\./g')
            mv -fv "$file" "build/baserom/${new_name}.${extension}"
        fi
    done

    # Convert to .img
    for i in ${super_list}; do 
        if [[ -f build/baserom/${i}.new.dat.br ]]; then
            ${tools_dir}/brotli -d build/baserom/${i}.new.dat.br >/dev/null 2>&1
            python3 ${tools_dir}/sdat2img.py \
                build/baserom/${i}.transfer.list \
                build/baserom/${i}.new.dat \
                build/baserom/images/${i}.img >/dev/null 2>&1
            rm -rf build/baserom/${i}.new.dat* build/baserom/${i}.transfer.list build/baserom/${i}.patch.*
        fi
    done
    green "[new.dat.br] unpack complete."

elif [[ ${baserom_type} == 'img' ]]; then
    blue "Extracting BASEROM containing .img files"
    mkdir -p build/baserom/images/
    unzip -q "${baserom}" -d build/baserom/tmp/ || \
        error "Extracting BASEROM error"
    # Move all img files.
    find build/baserom/tmp/ -type f -name "*.img" -exec mv -fv {} build/baserom/images/ \;
    rm -rf build/baserom/tmp/
    green "[*.img] extracted."
else
    error "Unknown base package type: ${baserom_type}"
    exit 1
fi


# ===== Extracting Porting Package =====
if [[ -n ${version_name} ]] && [[ -d build/${version_name} ]]; then 
    blue "Detected an existing extracted porting package cache folder ${version_name}; copying from it." \
         "Cached ${version_name} folder detected, copying..."
    IFS=',' read -ra PARTS <<< "$port_partition"
    for i in "${PARTS[@]}"; do
        cp -rfv "build/${version_name}/${i}.img" build/portrom/images/
    done

else
    mkdir -p build/${version_name}/ build/portrom/images/

    if [[ ${portrom_type} == 'payload' ]]; then
        blue "Extracting PORTROM [payload.bin]"
        payload_dumper -i "${port_partition}" -o "build/${version_name}/" "${portrom}"
        cp -rfv build/${version_name}/*.img build/portrom/images/
        green "[payload.bin] extracted."

    elif [[ ${portrom_type} == 'img' ]]; then
        blue "Extracting PORTROM containing .img files"
        # Convert comma-separated partition names into an array.
        IFS=',' read -ra PARTS <<< "$port_partition"

        # Construct decompression parameters
        declare -a unzip_targets=()
        for part in "${PARTS[@]}"; do
          unzip_targets+=("${part}.img" "${part}_a.img" "${part}_b.img")
        done

        blue "Extracting specific img files from PORTROM"

        # Extract only the .img file for the specified partition.
        unzip -q "${portrom}" "${unzip_targets[@]}" -d "build/${version_name}/" || \
        error "Failed to extract the specified img file; please check if the package contains ${port_partition}." \
          "Failed to extract specified img files from PORTROM."

         green "Selected partitions extracted successfully."
        find "build/${version_name}/" -type f -name "*.img" -exec cp -fv {} build/portrom/images/ \;
        green "Porting package [*.img] extracted."

    else
        error "Unknown port package type: ${portrom_type}"
        exit 1
    fi
fi

if [[ -n ${version_name} ]];then
    app_patch_folder=${version_name}
fi

for part in system product system_ext my_product my_manifest;do
    extract_partition build/baserom/images/${part}.img build/baserom/images    
done

# Move those to portrom folder. We need to pack those imgs into final port rom
for image in vendor odm my_company my_preload system_dlkm vendor_dlkm my_engineering;do
    if [ -f build/baserom/images/${image}.img ];then
        mv -f build/baserom/images/${image}.img build/portrom/images/${image}.img

        # Extracting vendor at first, we need to determine which super parts to pack from Baserom fstab. 
        extract_partition build/portrom/images/${image}.img build/portrom/images/

    fi
done

if [ ! -d build/portrom/images/system_dlkm ];then
        super_list="system system_ext vendor product my_product odm my_engineering my_stock my_heytap my_carrier my_region my_bigball my_manifest my_company my_preload"
fi
# Extract the partitions list that need to pack into the super.img
#super_list=$(sed '/^#/d;/^\//d;/overlay/d;/^$/d;/\^loop/d' build/portrom/images/vendor/etc/fstab.qcom \
#                | awk '{ print $1}' | sort | uniq)

# Decompose image
green "Starting extract portrom partition from img"
for part in ${super_list};do
    if [[ ! -d build/portrom/images/${part} ]]; then
        blue "Extracting [${part}]"

        (
        extract_partition "${work_dir}/build/portrom/images/${part}.img" "${work_dir}/build/portrom/images/" && \
        rm -rf "${work_dir}/build/baserom/images/${part}.img"
        ) &
    else
        yellow "跳过从PORTROM提取分区[${part}]" "Skip extracting [${part}] from PORTROM"
    fi
done
wait
rm -rf config

blue "Fetching ROM build prop."

# Android version
base_android_version=$(< build/baserom/images/system/system/build.prop grep "ro.build.version.release" |awk 'NR==1' |cut -d '=' -f 2)
port_android_version=$(< build/portrom/images/system/system/build.prop grep "ro.build.version.release" |awk 'NR==1' |cut -d '=' -f 2)
green "Android Version: BASEROM:[Android ${base_android_version}], PORTROM [Android ${port_android_version}]"

# SDK Version
base_android_sdk=$(< build/baserom/images/system/system/build.prop grep "ro.system.build.version.sdk" |awk 'NR==1' |cut -d '=' -f 2)
port_android_sdk=$(< build/portrom/images/system/system/build.prop grep "ro.system.build.version.sdk" |awk 'NR==1' |cut -d '=' -f 2)
green "SDK Version: BASEROM: [SDK ${base_android_sdk}], PORTROM: [SDK ${port_android_sdk}]"

# ROM Version
base_rom_version=$(<  build/baserom/images/my_manifest/build.prop grep "ro.build.display.id" | awk 'NR==1' | cut -d '=' -f 2 | cut -d "_" -f 2-)
port_rom_version=$(<  build/portrom/images/my_manifest/build.prop grep "ro.build.display.id" | awk 'NR==1' | cut -d '=' -f 2 | cut -d "_" -f 2-)
green "ROM Version: BASEROM: [${base_rom_version}], PORTROM: [${port_rom_version}] "

# Retrieving the ColorOS version number

base_device_code=$(< build/baserom/images/my_manifest/build.prop grep "ro.oplus.version.my_manifest" | awk 'NR==1' | cut -d '=' -f 2 | cut -d "_" -f 1)
port_device_code=$(< build/portrom/images/my_manifest/build.prop grep "ro.oplus.version.my_manifest" | awk 'NR==1' | cut -d '=' -f 2 | cut -d "_" -f 1)
green "Device Code: BASEROM: [${base_device_code}], PORTROM: [${port_device_code}]"

# Codename
base_product_device=$(< build/baserom/images/my_manifest/build.prop grep "ro.product.device" |awk 'NR==1' |cut -d '=' -f 2)
port_product_device=$(< build/portrom/images/my_manifest/build.prop grep "ro.product.device" |awk 'NR==1' |cut -d '=' -f 2)
green "Product Device: BASEROM: [${base_product_device}], PORTROM: [${port_product_device}]"

base_product_name=$(< build/baserom/images/my_manifest/build.prop grep "ro.product.name" |awk 'NR==1' |cut -d '=' -f 2)
port_product_name=$(< build/portrom/images/my_manifest/build.prop grep "ro.product.name" |awk 'NR==1' |cut -d '=' -f 2)
green "Product Name: BASEROM: [${base_product_name}], PORTROM: [${port_product_name}]"

base_product_model=$(< build/baserom/images/my_manifest/build.prop grep "ro.product.model" |awk 'NR==1' |cut -d '=' -f 2)
port_product_model=$(< build/portrom/images/my_manifest/build.prop grep "ro.product.model" |awk 'NR==1' |cut -d '=' -f 2)
green "Product Model: BASEROM: [${base_product_model}], PORTROM: [${port_product_model}]"
if grep -q "ro.vendor.oplus.market.name" build/baserom/images/my_manifest/build.prop;then
    base_market_name=$(< build/baserom/images/my_manifest/build.prop grep "ro.vendor.oplus.market.name" |awk 'NR==1' |cut -d '=' -f 2)
else
    base_market_name=$(< build/portrom/images/odm/build.prop grep "ro.vendor.oplus.market.name" |awk 'NR==1' |cut -d '=' -f 2)
fi

port_market_name=$(grep -r --include="*.prop"  --exclude-dir="odm" "ro.vendor.oplus.market.name" build/portrom/images/ | head -n 1 | awk "NR==1" | cut -d "=" -f2)

green "Market Name: BASEROM: [${base_market_name}], PORTROM: [${port_market_name}]"

base_my_product_type=$(< build/baserom/images/my_product/build.prop grep "ro.oplus.image.my_product.type" |awk 'NR==1' |cut -d '=' -f 2)
port_my_product_type=$(< build/portrom/images/my_product/build.prop grep "ro.oplus.image.my_product.type" |awk 'NR==1' |cut -d '=' -f 2)

green "My_Product Type: BASEROM: [${base_my_product_type}], PORTROM: [${port_my_product_type}]"

target_display_id=$(< build/portrom/images/my_manifest/build.prop grep "ro.build.display.id=" |awk 'NR==1' |cut -d '=' -f 2 | sed "s/$port_device_code/$base_device_code/g")

target_display_id_show=$(< build/portrom/images/my_manifest/build.prop grep "ro.build.display.id.show" |awk 'NR==1' |cut -d '=' -f 2 | sed "s/$port_device_code/$base_device_code/g") 

base_vendor_brand=$(< build/baserom/images/my_manifest/build.prop grep "ro.product.vendor.brand" |awk 'NR==1' |cut -d '=' -f 2)
port_vendor_brand=$(< build/portrom/images/my_manifest/build.prop grep "ro.product.vendor.brand" |awk 'NR==1' |cut -d '=' -f 2)

base_product_first_api_level=$(< build/baserom/images/my_manifest/build.prop grep "ro.product.first_api_level" |awk 'NR==1' |cut -d '=' -f 2)
port_product_first_api_level=$(< build/portrom/images/my_manifest/build.prop grep "ro.product.first_api_level" |awk 'NR==1' |cut -d '=' -f 2)

base_device_family=$(< build/baserom/images/my_product/build.prop grep "ro.build.device_family" |awk 'NR==1' |cut -d '=' -f 2)
target_device_family=$(< build/portrom/images/my_product/build.prop grep "ro.build.device_family" |awk 'NR==1' |cut -d '=' -f 2)

# Security Patch Date
portrom_version_security_patch=$(< build/portrom/images/my_manifest/build.prop grep "ro.build.version.security_patch" |awk 'NR==1' |cut -d '=' -f 2 )
port_oplusrom_version=$(< build/portrom/images/my_product/build.prop grep "ro.build.version.oplusrom.confidential" |awk 'NR==1' |cut -d '=' -f 2 )

#regionmark=$(< build/portrom/images/my_bigball/etc/region/build.prop grep "ro.vendor.oplus.regionmark" |awk 'NR==1' |cut -d '=' -f 2)
regionmark=$(find build/portrom/images/ -name build.prop -exec grep -m1 "ro.vendor.oplus.regionmark=" {} \; -quit | cut -d '=' -f2)

base_regionmark=$(find build/baserom/images/ -name build.prop -exec grep -m1 "ro.vendor.oplus.regionmark=" {} \; -quit | cut -d '=' -f2)
if [ -z "$base_regionmark" ]; then
  base_regionmark=$(find build/baserom/images/ -name build.prop -exec grep -m1 "ro.oplus.image.my_region.type=" {} \; -quit | cut -d '=' -f2 | cut -d '_' -f1)
fi

vendor_cpu_abilist32=$(< build/portrom/images/vendor/build.prop grep "ro.vendor.product.cpu.abilist32" |awk 'NR==1' |cut -d '=' -f 2 )

base_area=$(grep -r --include="*.prop" --exclude-dir="odm" "ro.oplus.image.system_ext.area" build/baserom/images/ | head -n1 | cut -d "=" -f2 | tr -d '\r')
base_brand=$(grep -r --include="*.prop" --exclude-dir="odm" "ro.oplus.image.system_ext.brand" build/baserom/images/ | head -n1 | cut -d "=" -f2 | tr -d '\r')

baseIsColorOSCN=false
baseIsOOS=false
baseIsRealmeUI=false
if [[ "$base_area" == "domestic" && "$base_brand" != "realme" ]]; then
    baseIsColorOSCN=true
elif [[ "$base_brand" == "realme" ]];then
    baseIsRealmeUI=true
elif [[ "$base_area" == "gdpr" && "$base_brand" == "oneplus" ]]; then
    baseIsOOS=true
fi

port_area=$(grep -r --include="*.prop" --exclude-dir="odm" "ro.oplus.image.system_ext.area" build/portrom/images/ | head -n1 | cut -d "=" -f2 | tr -d '\r')
port_brand=$(grep -r --include="*.prop" --exclude-dir="odm" "ro.oplus.image.system_ext.brand" build/portrom/images/ | head -n1 | cut -d "=" -f2 | tr -d '\r')

portIsColorOSGlobal=false
portIsOOS=false
portIsColorOS=false
portIsRealmeUI=false

port_oplusrom_version=$(get_oplusrom_version)
port_oplusrom_confidential_version=$(< build/portrom/images/my_manifest/build.prop grep "ro.build.version.oplusrom.confidential" |awk 'NR==1' |cut -d '=' -f 2)


if [[ "$port_brand" == "realme" ]];then
    portIsRealmeUI=true
fi

if [[ "$port_area" == "gdpr" && "$port_brand" != "oneplus" ]]; then
    portIsColorOSGlobal=true
elif [[ "$port_area" == "gdpr" && "$port_brand" == "oneplus" ]]; then
    portIsOOS=true
else
    portIsColorOS=true
fi


if grep -q "ro.build.ab_update=true" build/portrom/images/vendor/build.prop;  then
    is_ab_device=true
else
    is_ab_device=false

fi

if [[ ! -f build/portrom/images/system/system/bin/app_process32 && -n "$vendor_cpu_abilist32" ]]; then
    blue "64bit only portrom detected. convert vendor to 64bit-only"
    sed -i "s/ro.vendor.product.cpu.abilist=.*/ro.vendor.product.cpu.abilist=arm64-v8a/g" build/portrom/images/vendor/build.prop
    sed -i "s/ro.vendor.product.cpu.abilist32=.*/ro.vendor.product.cpu.abilist32=/g" build/portrom/images/vendor/build.prop
    sed -i "s/ro.zygote=.*/ro.zygote=zygote64/g" build/portrom/images/vendor/build.prop
    #cp -rfv 12p/32-libs/* build/portrom/images/
fi

if [[ -f 12p/${base_product_device}/config ]];then
   source 12p/${base_product_device}/config
fi
sed -i "s/ro.build.display.id=.*/ro.build.display.id=${target_display_id}/g" build/portrom/images/my_manifest/build.prop
sed -i "s/ro.product.first_api_level=.*/ro.product.first_api_level=${base_product_first_api_level}/g" build/portrom/images/my_manifest/build.prop


if  ! grep -q  "ro.build.display.id.show" build/portrom/images/my_manifest/build.prop ;then
    echo "ro.build.display.id.show=$target_display_id_show" >> build/portrom/images/my_manifest/build.prop
else
    sed -i "s/ro.build.display.id.show=.*/ro.build.display.id.show=${target_display_id_show}/g" build/portrom/images/my_manifest/build.prop
fi
sed -i '/ro.build.version.release=/d' build/portrom/images/my_manifest/build.prop
sed -i "s/ro.vendor.oplus.market.name=.*/ro.vendor.oplus.market.name=${base_market_name}/g" build/portrom/images/my_manifest/build.prop
sed -i "s/ro.vendor.oplus.market.enname=.*/ro.vendor.oplus.market.enname=${base_market_name}/g" build/portrom/images/my_manifest/build.prop


sed -i '/ro.oplus.watermark.betaversiononly.enable=/d' build/portrom/images/my_manifest/build.prop


BASE_PROP="build/baserom/images/my_manifest/build.prop"
PORT_PROP="build/portrom/images/my_manifest/build.prop"

KEYS="\.name= \.model= \.manufacturer= \.device= \.brand= \.my_product.type="

for k in $KEYS; do
    grep "$k" "$BASE_PROP" | while IFS='=' read -r key value; do
        if [[ "$key" == "ro.product.vendor.brand" ]]; then
            # Special handling: Force write OPPO
            sed -i "s|^$key=.*|$key=OPPO|" "$PORT_PROP" 
        elif grep -q "^$key=" "$PORT_PROP"; then
            sed -i "s|^$key=.*|$key=$value|" "$PORT_PROP"
        fi
    done
done
# OOS 16 mixed port
if [[ -n $vendor_cpu_abilist32 ]] ;then
    sed -i "/ro.zygote=zygote64/d" build/portrom/images/my_manifest/build.prop
    
{
    echo "ro.vendor.product.cpu.abilist32="
    echo "ro.vendor.product.cpu.abilist=arm64-v8a"
    echo "ro.zygote=zygote64"

} >> build/portrom/images/odm/build.prop
    
fi
# Other models may not have default.prop
for prop_file in $(find build/portrom/images/vendor/ -name "*.prop"); do
    vndk_version=$(< "$prop_file" grep "ro.vndk.version" | awk "NR==1" | cut -d '=' -f 2)
    if [ -n "$vndk_version" ]; then
        yellow "ro.vndk.version为$vndk_version" "ro.vndk.version found in $prop_file: $vndk_version"
        break  
    fi
done
base_vndk=$(find build/baserom/images/system_ext/apex -type f -name "com.android.vndk.v${vndk_version}.apex")
port_vndk=$(find build/portrom/images/system_ext/apex -type f -name "com.android.vndk.v${vndk_version}.apex")

if [ ! -f "${port_vndk}" ]; then
    yellow "target apex is missing, copying from baserom"
    cp -rf "${base_vndk}" "build/portrom/images/system_ext/apex/"
fi
for prop in $(find build/portrom/images -name "build.prop");do 
    sed -i "s/ro.build.version.security_patch=.*/ro.build.version.security_patch=${portrom_version_security_patch}/g" $prop
done


# Kaorios Toolbox
#if [[ ${portIsOOS} == true ]];then
#    blue "Implement Kaorios Toolbox"
#    git clone https://github.com/Wuang26/Kaorios-Toolbox.git tmp/kaorios
#    wget -O tmp/KaoriosToolbox.apk https://github.com/Wuang26/Kaorios-Toolbox/releases/download/V1.0.9/KaoriosToolbox-V1.0.9.apk
#    wget -O tmp/privapp_whitelist_com.kousei.kaorios.xml https://github.com/Wuang26/Kaorios-Toolbox/releases/download/V1.0.9/com.kousei.kaorios.xml
#    cp -rf build/portrom/images/system/system/framework/framework.jar tmp/kaorios/Toolbox-patcher/framework.jar
#    pushd tmp/kaorios/Toolbox-patcher/
#    chmod +x scripts/patcher.sh
#    ./scripts/patcher.sh framework.jar
#    popd
#    cp -rf tmp/kaorios/Toolbox-patcher/framework_patched.jar build/portrom/images/system/system/framework/framework.jar
#    mkdir build/portrom/images/system_ext/priv-app/KaoriosToolbox
#    cp -rf tmp/KaoriosToolbox.apk build/portrom/images/system_ext/priv-app/KaoriosToolbox/
#    cp -rf tmp/privapp_whitelist_com.kousei.kaorios.xml build/portrom/images/system_ext/etc/permissions/
#    chmod 755 build/portrom/images/system_ext/priv-app/KaoriosToolbox
#    chmod 644 build/portrom/images/system_ext/etc/permissions/privapp_whitelist_com.kousei.kaorios.xml
#    chmod 644 build/portrom/images/system_ext/priv-app/KaoriosToolbox/KaoriosToolbox.apk
#    echo "# Kaorios Toolbox required props" >> build/portrom/images/system/system/build.prop
#    echo "persist.sys.kaorios=kousei" >> build/portrom/images/system/system/build.prop
#    echo "ro.control_privapp_permissions=" >> build/portrom/images/system/system/build.prop
#fi

targetOplusService=$(find build/portrom/images/ -name "oplus-services.jar")

if [[ -f $targetOplusService ]];then
    blue "Removing GSM Restriction"
    cp -rf $targetOplusService tmp/$(basename $targetOplusService).bak
    java -jar bin/apktool/APKEditor.jar d -f -i $targetOplusService -o tmp/OplusService
    targetSmali=$(find tmp -type f -name "OplusBgSceneManager.smali")
    python3 bin/patchmethod.py $targetSmali "-isGmsRestricted"
    java -jar bin/apktool/APKEditor.jar b -f -i tmp/OplusService -o $targetOplusService
    blue "Removed GSM Restriction"

fi

if [[ ${port_oplusrom_confidential_version} == "V16.1.0" ]];then
    blue "Fixing mediaserver crashes"
    unzip -o devices/common/16.1-mediaserver-fix.zip -d build/portrom/images/ 
fi

#Unlock AI Call
targetAICallAssistant=$(find build/portrom/images/ -name "HeyTapSpeechAssist.apk")
if [[ -f $targetAICallAssistant ]];then
        blue "Unlock AI Call"
        cp -rf $targetAICallAssistant tmp/$(basename $targetAICallAssistant).bak
        java -jar bin/apktool/APKEditor.jar d -f -i $targetAICallAssistant -o tmp/HeyTapSpeechAssist $extra_args
        targetSmali=$(find tmp -type f -name "AiCallCommonBean.smali")
        python3 bin/patchmethod_v2.py $targetSmali getSupportAiCall -return true 
        find tmp/HeyTapSpeechAssist -type f -name "*.smali" -exec sed -i "s/sget-object \([vp][0-9]\+\), Landroid\/os\/Build;->MODEL:Ljava\/lang\/String;/const-string \1, \"PLG110\"/g" {} +
        java -jar bin/apktool/APKEditor.jar b -f -i tmp/HeyTapSpeechAssist -o $targetAICallAssistant $extra_args
        blue "AI Call unlocked and applied successfully." 
fi
# patch_smali_with_apktool "HeyTapSpeechAssist.apk" "com/heytap/speechassist/aicall/setting/config/AiCallCommonBean.smali" ".method public final getSupportAiCall()Z/,/.end method" ".method public final getSupportAiCall()Z\n\t.locals 1\n\tconst\/4 v0, 0x1\n\treturn v0\n.end method" "regex"

ota_patched=false
if [[ $regionmark == "CN" ]];then
    cp -rf devices/common/OTA_CN.apk build/portrom/images/system_ext/app/OTA/OTA.apk && ota_patched=true

else
    cp -rf devices/common/OTA_IN.apk build/portrom/images/system_ext/app/OTA/OTA.apk && ota_patched=true
fi


if [[ $ota_patched == "false" ]];then
    # Remove OTA dm-verity
    targetOTA=$(find build/portrom/images/ -name "OTA.apk")
    if [[ -f $targetOTA ]];then
        blue "Removing OTA dm-verity"
        cp -rf $targetOTA tmp/$(basename $targetOTA).bak
        java -jar bin/apktool/APKEditor.jar d -f -i $targetOTA -o tmp/OTA $extra_args
        targetSmali=$(find tmp -type f -path "*/com/oplus/common/a.smali")
        python3 bin/patchmethod_v2.py -d tmp/OTA -k ro.boot.vbmeta.device_state locked -return false 
        java -jar bin/apktool/APKEditor.jar b -f -i tmp/OTA -o $targetOTA $extra_args
         blue "Removed OTA dm-verity"
    fi
fi


    EXTENDED_MODELS=("RMX3842" "RMX3842IN" "RE5C84L1" "CPH2573IN" "CPH2573" "CPH2487" "RMX3843" "RMX3840" "RMX3840IN" "PLK110")

    targetAIUnit=$(find build/portrom/images/ -name "AIUnit.apk")
    MODEL=PLG110
    #PKZ110 Reno 14 Pro
    #CPH2723 OnePlus 13s
    #CPH2671 #Oppo Find N5 Global
    #CPH2749 OnePlus 15
    [[ $regionmark != CN ]] && MODEL=CPH2745

    if [[ -f $targetAIUnit ]];then
        blue "Unlock High-End AI features, Device Model: $MODEL"
        cp -rf $targetAIUnit tmp/$(basename $targetAIUnit).bak
        java -jar bin/apktool/APKEditor.jar d -f -i $targetAIUnit -o tmp/AIUnit $extra_args
        find tmp/AIUnit -type f -name "*.smali" -exec sed -i "s/sget-object \([vp][0-9]\+\), Landroid\/os\/Build;->MODEL:Ljava\/lang\/String;/const-string \1, \"$MODEL\"/g" {} +
        targetSmali=$(find tmp -type f -name "UnitConfig.smali")
        python3 bin/patchmethod_v2.py $targetSmali isAllWhiteConditionMatch
        python3 bin/patchmethod_v2.py $targetSmali isWhiteConditionsMatch
        python3 bin/patchmethod_v2.py $targetSmali isSupport

        unit_config_list=$(find tmp/AIUnit -type f -name "unit_config_list.json")
        jq --arg models_str "${EXTENDED_MODELS[*]}" '
    # Define an array variable.
    ($models_str | split(" ")) as $new_models
    |

    # Start performing a map operation on the input JSON array.
    map(
        if has("whiteModels") and (.whiteModels | type) == "string" then
        .whiteModels as $current |
        if $current == "" then
            .whiteModels = ($new_models | join(","))
        else
            ($current | split(",")) as $existing_models |
            ($new_models | map(select(. as $m | $existing_models | index($m) == null))) as $unique_models |
            if ($unique_models | length) > 0 then
            .whiteModels = $current + "," + ($unique_models | join(","))
            else . end
        end
        else . end
        |

        if has("minAndroidApi") then .minAndroidApi = 30 else . end
    )
    ' $unit_config_list > ${unit_config_list}.bak && mv ${unit_config_list}.bak ${unit_config_list}
        java -jar bin/apktool/APKEditor.jar b -f -i tmp/AIUnit -o $targetAIUnit $extra_args
        blue "AI features unlocked and AIUnit.apk updated." 
    fi

   # if [[ -f devices/common/xeutoolbox.zip ]] && [[ ${portIsColorOSGlobal} != true ]];then
   # blue "Integrated Xiami EU xeutoolbox"
    # this causes OOS/Cos 16.0.1 boot into bootloader
    #python3 bin/insert_selinux_policy.py build/portrom/images/system_ext/etc/selinux/system_ext_sepolicy.cil --config ${work_dir}/devices/common/xeu_toolbox_policy.json
    #echo "/system_ext/xbin/xeu_toolbox  u:object_r:xeu_toolbox_exec:s0" >> build/portrom/images/system_ext/etc/selinux/system_ext_file_contexts
    
  #  echo "/system_ext/xbin/xeu_toolbox  u:object_r:toolbox_exec:s0" >> build/portrom/images/config/system_ext_file_contexts
  #  echo "/system_ext/xbin/xeu_toolbox  u:object_r:toolbox_exec:s0" >> build/portrom/images/system_ext/etc/selinux/system_ext_file_contexts
  #  echo "(allow init toolbox_exec (file ((execute_no_trans))))" >> build/portrom/images/system_ext/etc/selinux/system_ext_sepolicy.cil
  #  unzip -o devices/common/xeutoolbox.zip -d build/portrom/images/
  #  blue "xeutoolbox Added"
  #  fi

    targetGallery=$(find build/portrom/images/ -name "OppoGallery2.apk")
    
    if [[ -f $targetGallery ]]; then
        blue "Unlock AI Editor"
        cp -rf $targetGallery tmp/$(basename $targetGallery).bak
        java -jar bin/apktool/APKEditor.jar d -f -i $targetGallery -o tmp/Gallery $extra_args
       # Spoof API level to 34 (Android 14) to force unlock AI capabilities
        python3 bin/patchmethod_v2.py -d tmp/Gallery -k "const-string.*\"ro.product.first_api_level\"" -hook "     const/16 reg, 0x22" 
        java -jar bin/apktool/APKEditor.jar b -f -i tmp/Gallery -o $targetGallery $extra_args
        blue "AI Editor Unlocked successfully." 
    fi
    

targetSettings=$(find build/portrom/images/ -name "Settings.apk")

if [[ $port_android_version -ge 16 ]];then
    if [[ -f $targetSettings ]];then
        blue "Adding credits to ROM version"
        cp -rf $targetSettings tmp/$(basename $targetSettings).bak
        java -jar bin/apktool/APKEditor.jar d -f -i $targetSettings -o tmp/Settings $extra_args
        targetSmali=$(find tmp -type f -name "AboutDeviceOtaUpdatePreference.smali")
        python3 bin/patchmethod.py $targetSmali updateOsVersion "    .registers 3
        const-string v0, \"${port_oplusrom_version} | SUMIT\"
        iget-object p0, p0, Lcom/oplus/settings/widget/preference/AboutDeviceOtaUpdatePreference;->mModelBuildNumber:Landroid/widget/TextView;
        if-eqz p0, :cond_b
        invoke-virtual {p0, v0}, Landroid/widget/TextView;->setText(Ljava/lang/CharSequence;)V
        :cond_b
        return-void"
        java -jar bin/apktool/APKEditor.jar b -f -i tmp/Settings -o $targetSettings $extra_args
    fi
fi

#Oneplus 15 Modify system launcher to fix home screen setting (putting previous version)
#cp -rf devices/common/OplusLauncher.apk build/portrom/images/system_ext/priv-app/OplusLauncher/

targetOplusLauncher=$(find build/portrom/images/ -name "OplusLauncher.apk")

if [[ -f $targetOplusLauncher ]] && [[ $base_product_first_api_level -gt 34 ]];then
     blue "Unlock RAM display"
     cp -rf $targetOplusLauncher tmp/$(basename $targetOplusLauncher).bak
     java -jar bin/apktool/APKEditor.jar d -f -i $targetOplusLauncher -o tmp/OplusLauncher $extra_args
     targetSmali=$(find tmp -type f -path "*/com/oplus/basecommon/util/SystemPropertiesHelper.smali")
     python3 bin/patchmethod_v2.py $targetSmali getFirstApiLevel ".locals 1\n\tconst/16 v0, 0x22\n\treturn v0"
     java -jar bin/apktool/APKEditor.jar b -f -i tmp/OplusLauncher -o $targetOplusLauncher $extra_args
fi

# AlwaysOnDisplay + LTPO 1 HZ + Smooth
targetSystemUI=$(find build/portrom/images/ -name "SystemUI.apk")

if [[ -f "$targetSystemUI" ]]; then
    blue "AlwaysOnDisplay + LTPO 1 HZ + Smooth"
    cp -rf $targetSystemUI tmp/$(basename $targetSystemUI).bak
    java -jar bin/apktool/APKEditor.jar d -f -i $targetSystemUI -o tmp/SystemUI $extra_args
    blue "Unlock panoramic full-screen AOD"
    targetSmoothTransitionControllerSmali=$(find tmp/SystemUI -type f -name "SmoothTransitionController.smali")
    python3 bin/patchmethod_v2.py "$targetSmoothTransitionControllerSmali" setPanoramicStatusForApplication
    python3 bin/patchmethod_v2.py "$targetSmoothTransitionControllerSmali" setPanoramicSupportAllDayForApplication

    targetAODDisplayUtilSmali=$(find tmp/SystemUI -type f -name "AODDisplayUtil.smali")
    python3 bin/patchmethod_v2.py "$targetAODDisplayUtilSmali" isPanoramicProcessTypeNotSupportAllDay -return false
    if [[ $base_product_first_api_level -gt 34 ]];then
    targetStatusBarFeatureOptionSmali=$(find tmp/SystemUI -type f -name "StatusBarFeatureOption.smali")
    python3 bin/patchmethod_v2.py "$targetStatusBarFeatureOptionSmali" isChargeVoocSpecialColorShow -return true
    targetAodFeatureOptionSmali=$(find tmp/SystemUI -type f -name "AodFeatureOption.smali")
    fi
    python3 bin/patchmethod_v2.py $targetAodFeatureOptionSmali isSupportRamLessAod -return true
    python3 bin/patchmethod_v2.py $targetAodFeatureOptionSmali isSupportLTPO1HzAOD -return true
    python3 bin/patchmethod_v2.py $targetAodFeatureOptionSmali isDisableAodAlwaysOnDisplayMode -return false
    python3 bin/patchmethod_v2.py $targetAodFeatureOptionSmali SmoothTransitionController -return true
    if [[ $regionmark != "CN" ]];then
        blue "Unlock MyDevice"
        targetSmali=$(find tmp -type f -name "FeatureOption.smali")
        python3 bin/patchmethod_v2.py $targetSmali isSupportMyDevice
    fi
    # tmp workaround
    for style_xml_file in $(find tmp/SystemUI -name "styles.xml");do 
        sed -i "s/style\/null/7f1403f6/g" $style_xml_file
    done
    java -jar bin/apktool/APKEditor.jar b -f -i tmp/SystemUI -o $targetSystemUI $extra_args
    blue "Unlocked panoramic full-screen AOD & Unlock MyDevice"
fi

targetAOD=$(find build/portrom/images/ -name "Aod.apk")

if [[ -f $targetAOD ]] && [[ $base_product_first_api_level -le 35 ]] ;then
    blue "Force-enable the Always-On Display (AOD) feature on older models."
    cp -rf $targetAOD tmp/$(basename $targetAOD).bak
    java -jar bin/apktool/APKEditor.jar d -f -i $targetAOD -o tmp/Aod $extra_args
    targetCommonUtilsSmali=$(find tmp -type f -path "*/com/oplus/aod/util/CommonUtils.smali")
    targetSettingsSmali=$(find tmp -type f -path "*/com/oplus/aod/util/SettingsUtils.smali")
    python3 bin/patchmethod_v2.py $targetCommonUtilsSmali isSupportFullAod -return true
    python3 bin/patchmethod_v2.py $targetCommonUtilsSmali isFirstApiLevelOS16 -return true
    python3 bin/patchmethod_v2.py $targetSettingsSmali getKeyAodAllDaySupportSettings -return true
    java -jar bin/apktool/APKEditor.jar b -f -i tmp/Aod -o $targetAOD $extra_args
fi

# Fix Battery PhoneCoolingTile crash
targetBattery=$(find build/portrom/images/ -name "Battery.apk")
if [[ -f $targetBattery ]];then
    blue "Fixing Battery PhoneCoolingTile crash"
    cp -rf $targetBattery tmp/$(basename $targetBattery).bak
    java -jar bin/apktool/APKEditor.jar d -f -i $targetBattery -o tmp/Battery $extra_args
    
    python3 bin/patchmethod_v2.py -d tmp/Battery/ -k "setComponentEnabledSetting" -return void
    
    java -jar bin/apktool/APKEditor.jar b -f -i tmp/Battery -o $targetBattery $extra_args
    blue "Battery fixed"
fi

yellow "Debloating..."

# Define all apps to remove
debloat_apps=(
    "HeartRateDetect" "Pictorial" "EAOnePlusStore" "OPBreathMode" "OPForum" 
    "OPMemberShip" "Facebook-appmanager" "GoogleLens" "Meet" "clouddpc" 
    "Facebook-installer" "Facebook-services" "INOnePlusStore" "GoogleOdad" 
    "PlayAutoInstallConfig_OnePlus" "RemoteControl" "ConsumerIRApp" "Facebook" 
    "GoogleFindMyDevice" "GoogleFitbit" "GoogleHome" "GoogleOne" "InstagramStub" 
    "Videos_del" "YTMusic" "Drive_del" "YouTube" "GoogleWallet" "CloudService" 
    "ChildrenSpace" "KeKeMarket" "LinktoWindows" "OplusGames" "FinShellWallet"
    "Gamecenter" "OPCommunity" "OplusQuickGame" "OPPOStore" "Music" "KeKeOplusThemeStore-CN"
    "TasWallet" "BeaconLink" "CarLink" "Browser" "KeKeThemeSpace" "Gemini" "AndroidAutoStub"
    "GoogleContacts" "GoogleDialer" "Messages"
)

# Apps to keep
kept_apps=("OppoNote2" "OppoWeather2" "OppoTranslation" "NewSoundRecorder" "OPWidget")

# Remove del-app directories
find build/portrom/images/ -maxdepth 3 -path "*/del-app/*" -type d 2>/dev/null | while read delapp; do
    app_name=$(basename "$delapp")
    if [[ ! " ${kept_apps[@]} " =~ " ${app_name} " ]]; then
        rm -rfv "$delapp"
    fi
done

# Remove specific apps
for app in "${debloat_apps[@]}"; do
    find build/portrom/images/ -type d -name "*$app*" 2>/dev/null -exec rm -rfv {} \;
done
    
rm -rf build/portrom/images/product/etc/auto-install*
rm -rf build/portrom/images/system/verity_key
rm -rf build/portrom/images/vendor/verity_key
rm -rf build/portrom/images/product/verity_key
rm -rf build/portrom/images/system/recovery-from-boot.p
rm -rf build/portrom/images/vendor/recovery-from-boot.p
rm -rf build/portrom/images/product/recovery-from-boot.p

#Fix Ringtones and notification sounds not showing in settings
#rm -rf build/portrom/images/my_product/res/*
cp -rf build/baserom/images/my_product/res/* build/portrom/images/my_product/res/
cp -rf build/portrom/images/my_product/res/audio/haptic_ringtone/output122HZ/* build/portrom/images/my_stock/media/audio/
#Fix for 13S
cp -rf build/portrom/images/my_product/res/audio/haptic_ringtone/output162HZ/* build/portrom/images/my_stock/media/audio/

# Modify PORT ROM Current
cp -rf build/baserom/images/my_product/etc/permissions/*.xml build/portrom/images/my_product/etc/permissions/
cp -rf build/baserom/images/my_product/etc/extension/*.xml build/portrom/images/my_product/etc/extension/
#cp -rf  build/baserom/images/my_product/etc/refresh_rate_config.xml build/portrom/images/my_product/etc/refresh_rate_config.xml
cp -rf  build/baserom/images/my_product/etc/sys_resolution_switch_config.xml build/portrom/images/my_product/etc/sys_resolution_switch_config.xml
cp -rf build/baserom/images/my_product/etc/permissions/com.oplus.sensor_config.xml build/portrom/images/my_product/etc/permissions/

# Modify PORT ROM Current PLK110
cp -rf 12p/my_product/etc/audio_policy_configuration.xml build/portrom/images/my_product/etc/
cp -rf 12p/my_product/etc/audio_policy_volumes.xml build/portrom/images/my_product/etc/
cp -rf 12p/my_product/etc/default_volume_tables.xml build/portrom/images/my_product/etc/
cp -rf 12p/my_product/etc/extension/com.oplus.app-features.xml build/portrom/images/my_product/etc/extension/
cp -rf 12p/my_product/etc/extension/com.oplus.oplus-feature.xml build/portrom/images/my_product/etc/extension/
cp -rf 12p/my_product/etc/permissions/com.dolby_v3_6.daxservice.xml build/portrom/images/my_product/etc/permissions/
cp -rf 12p/my_product/etc/permissions/oplus.feature.android.xml build/portrom/images/my_product/etc/permissions/
cp -rf 12p/my_product/etc/permissions/oplus.features.connectivity.xml build/portrom/images/my_product/etc/permissions/
cp -rf 12p/my_product/etc/permissions/oplus.product.feature_audio_v.xml build/portrom/images/my_product/etc/permissions/
cp -rf 12p/my_product/etc/permissions/oplus.product.feature_multimedia_unique.xml build/portrom/images/my_product/etc/permissions/
cp -rf 12p/my_product/etc/permissions/oplus.product.features_gameeco_common.xml build/portrom/images/my_product/etc/permissions/
#cp -rf 12p/my_product/overlay/android_framework_res_overlay.display.product.22877.apk build/portrom/images/my_product/overlay/
#cp -rf 12p/my_product/overlay/android_framework_res_overlay.product.22877.apk build/portrom/images/my_product/overlay/
#cp -rf 12p/my_product/overlay/aon_framework_res_overlay.display.product.apk build/portrom/images/my_product/overlay/
#cp -rf 12p/my_product/overlay/oplus_framework_res_overlay.display.product.22877.apk build/portrom/images/my_product/overlay/
# Fix Auto brightness
rm -rf build/portrom/images/my_product/vendor/etc/*
cp -rf build/baserom/images/my_product/vendor/etc/* build/portrom/images/my_product/vendor/etc/
rm -rf build/portrom/images/my_product/etc/fusionlight_profile
cp -rf build/baserom/images/my_product/etc/fusionlight_profile build/portrom/images/my_product/etc/
#cp -rf 12p/my_product/vendor/etc/display_apollo_list.xml build/portrom/images/my_product/vendor/etc/
#cp -rf 12p/my_product/vendor/etc/display_apollo_list_AA545_P_3_A0005_dsc_cmd_mode_panel.xml build/portrom/images/my_product/vendor/etc/
#cp -rf 12p/my_product/vendor/etc/display_brightness_app_list.xml build/portrom/images/my_product/vendor/etc/
#cp -rf 12p/my_product/vendor/etc/display_brightness_config_BOEAB727.xml build/portrom/images/my_product/vendor/etc/
#cp -rf 12p/my_product/vendor/etc/display_brightness_config_P_3.xml build/portrom/images/my_product/vendor/etc/
#cp -rf 12p/my_product/vendor/etc/display_brightness_config_TMAB727.xml build/portrom/images/my_product/vendor/etc/
#cp -rf 12p/my_product/vendor/etc/multimedia_display_feature_config.xml build/portrom/images/my_product/vendor/etc/
cp -rf 12p/system/etc/audio_effects.xml build/portrom/images/system/system/etc/

#Add Stock camera + Beauty Filter
#rm -rf build/portrom/images/my_product/app/OplusCamera
#cp -rf build/baserom/images/my_product/app/OplusCamera build/portrom/images/my_product/app/
#rm -rf build/portrom/images/my_product/etc/camera
#cp -rf build/baserom/images/my_product/etc/camera build/portrom/images/my_product/etc/
#New
#cp -rf 12p/my_product/etc/camera/engineer_camera_config.json build/portrom/images/my_product/etc/camera/

#cp -rf build/baserom/images/my_product/vendor/* build/portrom/images/my_product/vendor/
rm -rf  build/portrom/images/my_product/overlay/*display*[0-9]*.apk
for overlay in $(find build/baserom/images/ -type f -name "*${base_my_product_type}*".apk);do
    cp -rf $overlay build/portrom/images/my_product/overlay/
done

blue "Modifying build.prop"

#change the locale to English
export LC_ALL=en_US.UTF-8
buildDate=$(date -u +"%a %b %d %H:%M:%S UTC %Y")
buildUtc=$(date +%s)
for i in $(find build/portrom/images -type f -name "build.prop");do
    blue "modifying ${i}"
    # sed -i "s/ro.build.date=.*/ro.build.date=${buildDate}/g" ${i}
    # sed -i "s/ro.build.date.utc=.*/ro.build.date.utc=${buildUtc}/g" ${i}
    # sed -i "s/ro.odm.build.date=.*/ro.odm.build.date=${buildDate}/g" ${i}
    # sed -i "s/ro.odm.build.date.utc=.*/ro.odm.build.date.utc=${buildUtc}/g" ${i}
    # sed -i "s/ro.vendor.build.date=.*/ro.vendor.build.date=${buildDate}/g" ${i}
    # sed -i "s/ro.vendor.build.date.utc=.*/ro.vendor.build.date.utc=${buildUtc}/g" ${i}
    # sed -i "s/ro.system.build.date=.*/ro.system.build.date=${buildDate}/g" ${i}
    # sed -i "s/ro.system.build.date.utc=.*/ro.system.build.date.utc=${buildUtc}/g" ${i}
    # sed -i "s/ro.product.build.date=.*/ro.product.build.date=${buildDate}/g" ${i}
    # sed -i "s/ro.product.build.date.utc=.*/ro.product.build.date.utc=${buildUtc}/g" ${i}
    # sed -i "s/ro.system_ext.build.date=.*/ro.system_ext.build.date=${buildDate}/g" ${i}
    # sed -i "s/ro.system_ext.build.date.utc=.*/ro.system_ext.build.date.utc=${buildUtc}/g" ${i}
    sed -i "s/persist.sys.timezone=.*/persist.sys.timezone=Asia\/Shanghai/g" ${i}
    # Globally replace device_code
    sed -i "s/$port_device_code/$base_device_code/g" ${i}
    sed -i "s/$port_product_model/$base_product_model/g" ${i}
    sed -i "s/$port_product_name/$base_product_name/g" ${i}
    sed -i "s/$port_my_product_type/$base_my_product_type/g" ${i}
    sed -i "s/$port_product_device/$base_product_device/g" ${i}
    # Add build user information.
    sed -i "s/ro.build.user=.*/ro.build.user=${build_user}/g" ${i}
    sed -i "s/ro.build.host=.*/ro.build.host=${build_host}/g" ${i}
    sed -i "s/ro.build.display.id=.*/ro.build.display.id=${target_display_id}/g" ${i}
    sed -i "s/ro.oplus.radio.global_regionlock.enabled=.*/ro.oplus.radio.global_regionlock.enabled=false/g" ${i}
    sed -i "s/persist.sys.radio.global_regionlock.allcheck=.*/persist.sys.radio.global_regionlock.allcheck=false/g" ${i}
    sed -i "s/ro.oplus.radio.checkservice=.*/ro.oplus.radio.checkservice=false/g" ${i}
    sed -i "s/persist.sys.oplus.anim_level=.*/persist.sys.oplus.anim_level=2/g" ${i}
    # Bluetooth Fix
    sed -i "s/persist.sys.oplus.bt.le_audio=.*/persist.sys.oplus.bt.le_audio=false/g" ${i}
    if [[ $portIsColorOSGlobal == true ]];then
        sed -i 's/=OnePlus[[:space:]]*$/=OPPO/' ${i}
    fi

done

remove_prop_v2 "persist.oplus.software.alertslider.location"

base_rom_density=$(grep "ro.sf.lcd_density" --include="*.prop" -r build/baserom/images/my_product | head -n 1 | cut -d "=" -f2)
[ -z ${base_rom_density} ] && base_rom_density=480

# brand require lowercase 
if [[ ${base_vendor_brand,,} != ${port_vendor_brand,,} ]] && [[ $portIsColorOSGlobal == false ]];then
    # Global ColorOS needs to be Oppo brand or stuck on 
    sed -i "s/ro.oplus.image.system_ext.brand=.*/ro.oplus.image.system_ext.brand=${base_vendor_brand,,}/g" build/portrom/images/system_ext/etc/build.prop
fi

# Fix Bootloop
if [[ -f build/baserom/images/my_product/etc/extension/sys_game_manager_config.json ]];then
    cp -rf build/baserom/images/my_product/etc/extension/sys_game_manager_config.json build/portrom/images/my_product/etc/extension/
else
    rm -rf build/portrom/images/my_product/etc/extension/sys_game_manager_config.json
fi

if [[ ! -f build/baserom/images/my_product/etc/extension/sys_graphic_enhancement_config.json ]];then
    rm -rf build/portrom/images/my_product/etc/extension/sys_graphic_enhancement_config.json
else
    cp -rf build/baserom/images/my_product/etc/extension/sys_graphic_enhancement_config.json build/portrom/images/my_product/etc/extension/
fi

SPROP_FILE="build/portrom/images/my_product/build.prop"

# Remove Audio Props (Causing Distortion)
sed -i '/ro.oplus.audio.effect.type/d' $SPROP_FILE
sed -i '/ro.audio.spatializer_type/d' $SPROP_FILE
sed -i '/audio.spatializer.pose_predictor_type/d' $SPROP_FILE
sed -i '/ro.oplus.audio.holo_audio_version/d' $SPROP_FILE
sed -i '/ro.oplus.audio.aidl_volume/d' $SPROP_FILE
sed -i '/ro.oplus.audio.game_low_latency/d' $SPROP_FILE
sed -i '/ro.oplus.audio.speaker_clean/d' $SPROP_FILE
sed -i '/ro.oplus.audio.support.low_latency_game_effect/d' $SPROP_FILE
sed -i '/ro.oplus.audio.support.low_latency_game_effect.show_ui/d' $SPROP_FILE
sed -i '/persist.oplus.audio.spllimit.support/d' $SPROP_FILE
sed -i '/persist.oplus.software.audio.right_volume_key/d' $SPROP_FILE
sed -i '/ro.oplus.audio.product.para/d' $SPROP_FILE
sed -i '/ro.oplus.audio.support.stepless_volume/d' $SPROP_FILE
sed -i '/ro.oplus.audio.ring_output_setting_support/d' $SPROP_FILE
sed -i '/persist.sys.oplus.audio.np_noise/d' $SPROP_FILE
sed -i '/ro.oplus.audio.effect.speaker_geq/d' $SPROP_FILE
sed -i '/ro.oplus.audio.support.audio_sharing/d' $SPROP_FILE
sed -i '/ro.audio.spatializer_enabled/d' $SPROP_FILE
sed -i '/ro.oplus.audio.support.ocar/d' $SPROP_FILE
sed -i '/ro.oplus.audio.thermal_control/d' $SPROP_FILE

# Remove Display Props (Potential Audio Sync Issues)
sed -i '/ro.display.brightness.dobly.enter.rate/d' $SPROP_FILE
sed -i '/ro.display.brightness.dobly.exit.rate/d' $SPROP_FILE
sed -i '/persist.sys.feature.dolby_vision/d' $SPROP_FILE
sed -i '/persist.sys.feature.dolby_vision_app/d' $SPROP_FILE
sed -i '/persist.sys.feature.hdr_vision_app/d' $SPROP_FILE

# Remove Haptic Props (Could Interfere with Audio)
sed -i '/ro.oplus.haptic.lra_value_set/d' $SPROP_FILE
sed -i '/ro.oplus.haptic.lra_range_min/d' $SPROP_FILE
sed -i '/ro.oplus.haptic.lra_range_gap1/d' $SPROP_FILE
sed -i '/ro.oplus.haptic.lra_range_gap2/d' $SPROP_FILE
sed -i '/ro.oplus.haptic.lra_range_gap3/d' $SPROP_FILE
sed -i '/ro.oplus.haptic.lra_range_gap4/d' $SPROP_FILE
sed -i '/ro.oplus.haptic.lra_range_max/d' $SPROP_FILE
sed -i '/ro.oplus.haptic.lra_level_low/d' $SPROP_FILE
sed -i '/ro.oplus.haptic.lra_level_middle/d' $SPROP_FILE
sed -i '/ro.oplus.haptic.lra_level_middle1/d' $SPROP_FILE
sed -i '/ro.oplus.haptic.lra_level_middle2/d' $SPROP_FILE
sed -i '/ro.oplus.haptic.lra_level_high/d' $SPROP_FILE

echo "# Realme 12 Pro Audio Config" >> $SPROP_FILE
echo "ro.oplus.audio.thermal_control=0" >> $SPROP_FILE
echo "ro.oplus.audio.support.ocar=0" >> $SPROP_FILE
echo "ro.audio.spatializer_enabled=false" >> $SPROP_FILE
echo "ro.vendor.dolby.dax.version=DAX3_3.8.5.20_r1" >> $SPROP_FILE
echo "ro.vendor.dolby.model=PAFM00" >> $SPROP_FILE
echo "ro.vendor.dolby.device=OP46C3" >> $SPROP_FILE
echo "ro.vendor.dolby.manufacturer=OPLUS" >> $SPROP_FILE
echo "ro.vendor.dolby.brand=OPLUS" >> $SPROP_FILE
echo "ro.oplus.audio.dolby_multi_config=true" >> $SPROP_FILE
echo "persist.vendor.audio_hal.dsp_bit_width_enforce_mode=24" >> $SPROP_FILE
echo "ro.oplus.audio.effect.type=dolby" >> $SPROP_FILE
echo "ro.oplus.audio.notsupport.audioscence=1" >> $SPROP_FILE
echo "persist.vendor.service.bt.adv_audio_mask=0" >> $SPROP_FILE
echo "persist.bluetooth.smart_audio.feature_mask=0x07DA" >> $SPROP_FILE
echo "ro.oplus.audio.speaker_clean=true" >> $SPROP_FILE
echo "ro.oplus.audio.ring_output_setting_support=true" >> $SPROP_FILE
echo "ro.oplus.audio.thermal_control=1" >> $SPROP_FILE
echo "ro.oplus.audio.support.ocar=1" >> $SPROP_FILE
echo "ro.oplus.audio.support.qva_record=1" >> $SPROP_FILE
echo "ro.audio.asyncdump.support=1" >> $SPROP_FILE
echo "ro.audio.setux.disable=true" >> $SPROP_FILE

if [[ $(cat build/baserom/images/my_product/build.prop | grep "ro.oplus.audio.effect.type" | cut -d "=" -f 2) == "dolby" ]] ;then
   blue "Fix Dolby + App Specific volume adjustment for SM6450"
    #cp $source_dolby_lib build/portrom/images/system_ext/lib64/
    unzip -o devices/common/dolby_fix.zip -d build/portrom/images/ 
fi

mkdir -p build/portrom/images/my_product/etc/splus/
cp -rf 12p/build.prop build/portrom/images/my_product/etc/splus/
#sed -i "s/ro.vendor.oplus.market.name=.*/ro.vendor.oplus.market.name=${base_market_name}/g" build/portrom/images/my_product/etc/splus/build.prop
#sed -i "s/ro.vendor.oplus.market.enname=.*/ro.vendor.oplus.market.enname=${base_market_name}/g" build/portrom/images/my_product/etc/splus/build.prop
{
    echo "ro.vendor.oplus.market.name=${base_market_name}"
    echo "ro.vendor.oplus.market.enname=${base_market_name}"

} >> build/portrom/images/my_product/etc/splus/build.prop


propfile="build/portrom/images/my_product/etc/splus/build.prop"

if [[ $portIsColorOSGlobal == true ]]; then
    MODEL_MAGIC="CPH2659,BRAND:OPPO"
    MODEL_AIUNIT="CPH2659,BRAND:OPPO"

elif [[ $portIsOOS == true ]]; then
    MODEL_MAGIC="CPH2659,BRAND:OPPO"
    MODEL_AIUNIT="CPH2745,BRAND:OnePlus"

else
    MODEL_MAGIC="PLK110,BRAND:OnePlus"
    MODEL_AIUNIT="PLK110,BRAND:OnePlus"
fi

{
    echo "persist.oplus.prophook.com.oplus.ai.magicstudio=MODEL:${MODEL_MAGIC}"
    echo "persist.oplus.prophook.com.oplus.aiunit=MODEL:${MODEL_AIUNIT}"
} >> "$propfile"

if [[ $port_vendor_brand == "realme" ]];then
    echo "persist.oplus.prophook.com.coloros.smartsidebar=\"BRAND:realme\"" >> "$propfile"
fi

remove_prop_v2 "ro.oplus.resolution"
remove_prop_v2 "ro.oplus.display.wm_size_resolution_switch.support"
remove_prop_v2 "ro.density.screenzoom"
remove_prop_v2 "ro.oplus.resolution"
remove_prop_v2 "ro.oplus.density.qhd_default"
remove_prop_v2 "ro.oplus.density.fhd_default"
remove_prop_v2 "ro.oplus.key.actionbutton"
remove_prop_v2 "ro.oplus.audio.support.foldingmode"
remove_prop_v2 "ro.config.fold_disp"
remove_prop_v2 "persist.oplus.display.fold.support"

remove_prop_v2 "ro.vendor.mtk"
remove_prop_v2 "ro.oplus.mtk"
# OnePlus 8T: Fix OpSynergy crash 
remove_prop_v2 "persist.sys.oplus.wlan.atpc.qcom_use_iw"

remove_prop_v2 "ro.product.oplus.cpuinfo"
if [[ $base_android_version -lt 15 ]] && [[ $port_android_version -gt 15 ]];then
    remove_prop_v2 "ro.lcd.display.screen" 
    remove_prop_v2 "ro.display.brightness"
    remove_prop_v2 "ro.oplus.lcd.display"
    #remove_prop_v2 "ro.display.brightness.curve.name" force
fi

add_prop_v2 "ro.oplus.game.camera.support_1_0" "true"
add_prop_v2 "ro.oplus.audio.quiet_start" "true"
if [[ $portIsOOS == "true" ]];then
    remove_prop_v2 "ro.oplus.camera.quickshare.support" force
fi
add_prop_v2 "ro.sf.lcd_density" "${base_rom_density}"

if [[ $regionmark != "CN" ]];then
   for i in com.android.contacts com.android.incallui com.android.mms com.oplus.blacklistapp com.oplus.phonenoareainquire com.ted.number; do 
        sed -i "/$i/d" build/portrom/images/my_stock/etc/config/app_v2.xml
   done
fi

# Features Extension

oplus_features=(
    "oplus.software.directservice.finger_flashnotes_enable^小布记忆" 
    "oplus.software.support_quick_launchapp"  
    "oplus.software.support_blockable_animation" 
    "oplus.software.support.zoom.multi_mode" 
    #"oplus.software.radio.networkless_support^无网畅聊" 
    #"oplus.software.display.ai_eyeprotect_v1_support^AI护眼"
    "oplus.software.display.reduce_white_point^降低白点值"
    "oplus.software.audio.media_control"
    "oplus.software.support.zoom.open_wechat_mimi_program"
    "oplus.software.support.zoom.center_exit"
    "oplus.software.support.zoom.game_enter" 
    "oplus.software.coolex.support"
    "oplus.software.display.game.dapr_enable"
    "oplus.software.display.eyeprotect_game_support"
    "oplus.software.multi_app.volume.adjust.support^多音量调节（A13机型没有）" 
    "oplus.software.systemui.navbar_pick_color^15.0.2.201新增"
    "oplus.software.string_gc_support"
    "oplus.software.display.rgb_ball_support^色温调节球"
    "oplus.software.camera_volume_quick_launch" #GT5Pro
    "oplus.software.display.intelligent_color_temperature_support"
    "oplus.software.display.oha_support"
    "oplus.software.display.smart_color_temperature_rhythm_health_support"
    "oplus.software.display.mura_enhance_brightness_support"
    "oplus.software.audio.assistant_volume_support"
    "oplus.software.audio.volume_default_adjust"
    "oplus.software.notification_alert_support_fifo"
    "oplus.software.game_scroff_act_preload"
    "oplus.software.display.game_dark_eyeprotect_support^游戏助手夜晚护眼"
    "oplus.software.systemui.navbar_pick_color^小横条拾取颜色优化"
    "oplus.software.smart_sidebar_video_assistant^侧边栏视频助手"
    "oplus.video.audio.volume.enhancement^视频音量增强" 
    "oplus.software.display.lux_small_debounce_expand_support"
    "oplus.hardware.display.no_bright_eyes_low_freq_strobe^低亮度屏闪"
    "oplus.software.audio.super_volume_4x^400%超级音量"
    "oplus.software.radio.networkless_sms_support"
    "com.oplus.location.car_phone_connection"
   "oplus.software.display.enhance_brightness_with_uidimming^LocalHDR"
    "oplus.software.adaptive_smooth_animation^山海通信网络引擎"
    "oplus.software.radio.ai_link_boost"
    "oplus.software.radio.ai_link_boost_notification"
    "oplus.software.radio.ai_link_boost_railway_notification"
    "oplus.software.systemui.pin_task^钉到流体云"
    "oplus.software.radio.hfp_comm_shared_support^iPhone互联"
    "oplus.hardware.display.motion_sickness^晕动舒缓提示"
)

for oplus_feature in ${oplus_features[@]}; do 
    add_feature_v2 oplus_feature $oplus_feature
done

if [[ $vndk_version -gt 33 ]];then
 add_feature_v2 oplus_feature "oplus.software.radio.networkless_support^无网畅聊"
fi

app_features=(
    "os.personalization.flip.agile_window.enable"
    "os.personalization.wallpaper.live.ripple.enable"
    "com.oplus.infocollection.screen.recognition"
    "os.graphic.gallery.os15_secrecy^^args=\"boolean:true\""
    "com.coloros.colordirectservice.cm_enable^^args=\"boolean:true\""
    "com.oplus.exserviceui.feature_zoom_drag"
    "feature.hottouch.anim.support"
    "os.charge.settings.longchargeprotection.ai"
    "os.charge.settings.smartchargeswitch.open"
    "com.oplus.eyeprotect.ai_intelligent_eye_protect_support"
    "com.android.settings.network_access_permission"
    "os.charge.settings.batterysettings.batteryhealth^电池健康度"
    "com.oplus.mediaturbo.service"
    "com.oplus.mediaturbo.game_live^直播助手"
    "oplus.aod.wakebyclick.support^点击屏幕唤醒息屏"
    "com.oplus.screenrecorder.area_record^区域截图^args=\"boolean:true\""
    "com.oplus.systemui.panoramic_aod.enable^^args=\"boolean:true\""
    "com.android.systemui.qs_deform_enable^^args=\"boolean:true\""
    "com.oplus.mediaturbo.tencent_meeting^腾讯会议^args=\"boolean:true\""
    "com.oplus.note.aigc.ai_rewrtie.support^AI帮写"
    #"feature.super_settings_smart_touch_v2.support^隔膜触控V2"
    "com.oplus.games.show_bypass_charging_when_gameapps^旁路供电^args=\"boolean:true\""
    "com.oplus.wallpapers.livephoto_wallpaper^^args=\"boolean:true\""
    "com.oplus.battery.autostart_limit_num^^args=\"String:8|10-16|15-24|20\""
    "com.android.launcher.recent_lock_limit_num^^args=\"String:8|10-16|15-24|20\""
    "com.oplus.battery.whitelist_vowifi^^args=\"boolean:true\""
    "com.oplus.battery.support.smart_refresh" # GT5Pro
    "com.oplus.battery.life.mode.notificate^^args=\"int:1\"" # 13T indicate if the device is support life mode 1.0：1 2.0：2 
    "feature.support.game.AI_PLAY" #GT5Pro
    "feature.support.game.AI_PLAY_version3" # GT5Pro

    "feature.super_app_alive.support_min_ram^^args=\"int:12\""
    "feature.super_app_alive.support_flag^^args=\"int:15\""
    "feature.super_alive_game.support^^args=\"int:1\""
    "feature.super_settings_smart_touch.support^隔膜触控V1"
    "com.android.launcher.folder_content_recommend_disable"
    "com.android.launcher.rm_disable_folder_footer_ad"
    "feature.support.game.ASSIST_KEY"
    "oplus.software.vibration_custom"
    "com.oplus.smartmediacontroller.lss_assistant_enable^侧边栏声音分轨助手"
    # "com.android.incallui.share_screen_and_touch_cmd_support^电话触摸分享与屏幕共享" 会导致OOS 拨打电话崩溃
    "com.oplus.phonemanager.ai_voice_detect^合成语音^args=\"int:1\""
    "com.oplus.directservice.aitoolbox_enable^^args=\"boolean:true\""
    "com.coloros.support_gt_boost^^args=\"boolean:true\""
    "com.oplus.aicall.call_translate"
    "com.oplus.gesture.camera_space_gesture_support^隔空手势" #需要替换RM设备的OplusGesture App才能开启
    "com.oplus.gesture.intelligent_perception"
    "com.oplus.dmp.aiask_enable^AI搜索^args=\"int:1\""
    "os.graphic.gallery.photoeditor.aibesttake^最佳摄影功能^args=\"int:1\""
    "com.oplus.tips.os_recommend_page_index^新功能推荐^args=\"String:indexOS15_0_2_new\""
    "com.oplus.mediaturbo.transcoding^^args=\"boolean:true\""
    "com.android.launcher.app_advice_autoadd^^args=\"boolean:true\""
    "com.android.launcher.INDICATOR_BREENO_ENTRY_ENABLE^系统桌面小布提示^args=\"boolean:true\""
    #ColorOS 16 new added
    "com.oplus.systemui.panoramic_aod.enable^AOD^args=\"boolean:true\""
    "oplus.software.disable_aod_all_day_mode^^args=\"boolean:false\""
    "com.oplus.systemui.panoramic_aod_all_day_default_open.enable^^args=\"boolean:true\""
    "com.oplus.systemui.panoramic_aod_all_day.enable^^args=\"boolean:true\""
    "oplus_keyguard_panoramic_aod_all_day_support^^args=\"boolean:true\""
    "com.oplus.securityguard.sample.feature_enable^安全管家相关^args=\"boolean:true\""
    "com.oplus.aiwriter.input_entrance_enabled^^args=\"boolean:true\""
    "com.oplus.persona.card_datamining_support^^args=\"boolean:true\""
    "os.graphic.gallery.collage.livephoto^^args=\"boolean:true\""
    "com.android.systemui.qs_deform_enable^^args=\"boolean:true\""
    "com.oplus.wallpapers.ai_camera_movement^^args=\"boolean:true\""
    "com.oplus.wallpapers.livephoto_wallpaper_support_hdr^^args=\"boolean:true\""
    "com.oplus.wallpapers.livephoto_wallpaper_support_4k^^args=\"boolean:true\""
    "com.oplus.gallery3d.aihd_support"
    "os.graphic.gallery.collage.asset_bounds_break^出圈^args=\"boolean:true\""
    "os.graphic.gallery.collage.livephoto^^args=\"boolean:true\""
)
for app_feature in ${app_features[@]}; do 
    add_feature_v2 app_feature $app_feature
done
add_feature_v2 permission_oplus_feature "oplus.software.game.cold.start.speedup.enable"
add_feature_v2 permission_feature "com.plus.press_power_botton_experiment"
add_feature_v2 permission_feature "oplus.video.hdr10_support"
add_feature_v2 permission_feature "oplus.video.hdr10plus_support"
add_feature_v2 permission_feature "oppo.display.screen.gloablehbm.support"
add_feature_v2 permission_feature "oppo.high.brightness.support"
add_feature_v2 permission_feature "oppo.multibits.dimming.support"
add_feature_v2 permission_feature "oplus.software.display.refreshrate_default_smart"
remove_feature "oplus.power.wirelesschgwhenwired.support"
remove_feature "com.oplus.battery.wireless.charging.notificate"
remove_feature "os.charge.settings.wirelesscharge.support"
remove_feature "os.charge.settings.wirelesscharging.power"
remove_feature "os.charge.settings.wirelesschargingcoil.position"
remove_feature "oplus.power.onwirelesscharger.support"

# Call recording restrictions
xmlstarlet ed -L -d '//app_feature[@name="com.android.incallui.support_call_record_prompt_mcc"]' build/portrom/images/my_stock/etc/extension/com.oplus.app-features.xml 

xmlstarlet ed -L -d '//app_feature[@name="com.android.incallui.hide_call_record_mcc"]' build/portrom/images/my_stock/etc/extension/com.oplus.app-features.xml

for pkg in com.oplus.aimemory com.oplus.appbooster; do 
    if ! grep -q "<enable pkg=\"$pkg\"" build/portrom/images/my_product/etc/config/app_v2.xml;then
        sed -i "/<\/app>/i\  <enable pkg=\"$pkg\" priority=\"7\"/>" build/portrom/images/my_product/etc/config/app_v2.xml
    fi
done

# High-intensity mode selector switch
add_feature_v2 oplus_feature "oplus.software.display.manual_hbm.support"
add_prop_v2 "ro.oplus.display.sell_mode.max_normal_nit" "800"

add_feature "android.hardware.biometrics.face"  build/portrom/images/my_product/etc/permissions/android.hardware.fingerprint.xml


add_feature_v2 oplus_feature "oplus.software.display.smart_color_temperature_rhythm_health_support"

#Vocal Enhancement
add_feature "oplus.hardware.audio.voice_isolation_support" build/portrom/images/my_product/etc/permissions/oplus.product.feature_multimedia_unique.xml
add_feature "oplus.hardware.audio.voice_denoise_support" build/portrom/images/my_product/etc/permissions/oplus.product.feature_multimedia_unique.xml

remove_feature "oplus.software.display.wcg_2.0_support" ##Fixed soft reboot when switching screen color modes
remove_feature "oplus.software.display.origin_roundcorner_support"
remove_feature "oplus.software.vibration_ring_mute"
remove_feature  "oplus.software.vibration_alarm_clock"
remove_feature  "oplus.software.vibration_ringtone"
remove_feature  "oplus.software.vibration_threestage_key"
remove_feature "oppo.common.support.curved.display"
remove_feature "oplus.feature.largescreen"
remove_feature "oplus.feature.largescreen.land"
remove_feature "oplus.software.audio.audioeffect_support"
remove_feature "oplus.software.audio.audiox_support"
remove_feature "oppo.breeno.three.words.support"
remove_feature "oplus.software.vibrator_qcom_lmvibrator"
remove_feature "oplus.hardware.vibrator_style_switch"
remove_feature "oplus.software.vibrator_luxunvibrator"
remove_feature "oplus.software.palmprint_non_unify"
remove_feature "oplus.software.palmprint_v1"
remove_feature "oplus.software.palmprint"
remove_feature "com.android.settings.processor_detail_gen2"
remove_feature "com.android.settings.processor_detail"
#remove_feature "os.charge.settings.batterysettings.batteryhealth"
remove_feature "oplus.software.display.adfr_v32_hp"  #OOS: App crashes when accessing recent apps/memory view.

remove_feature "com.oplus.battery.phoneusage.screenon.hide"

# Remove eSIM (embedded SIM) support
EUICC_GOOGLE=$(find build/portrom/images/ -name "EuiccGoogle" -type d )
if [[ -d $EUICC_GOOGLE ]];then
    rm -rfv $EUICC_GOOGLE
    remove_feature "android.hardware.telephony.euicc"
    remove_feature "oplus.software.radio.esim_support_sn220u"
    remove_feature "oplus.software.radio.esim_support"
    remove_feature "com.android.systemui.keyguard_support_esimcard"
fi

sourceOvoiceManagerService=$(find build/baserom/images/my_product -type d -name "OVoiceManagerService")
if [[ -d "$sourceOvoiceManagerService" ]];then
    targetOvoiceManagerService=$(find build/portrom/images/my_product -type d -name "OVoiceManagerService")
    if [[ -d "$targetOvoiceManagerService" ]];then
       # rm -rfv $targetOvoiceManagerService/* 
        cp -rfv $sourceOvoiceManagerService/* $targetOvoiceManagerService/
    else
        cp -rfv $sourceOvoiceManagerService build/portrom/images/my_product/priv-app/
    fi
fi

#fix chinese char
find build/portrom/images/config -type f -name "*file_contexts" \
        -exec perl -i -ne 'print if /^[\x00-\x7F]+$/' {} \;
#find build/portrom/images/config -type f -name "*file_contexts" -exec sed -i -E '/[\x{4e00}-\x{9fa5}]/d' {} \;

baseCarrierConfigOverlay=$(find build/baserom/images/ -type f -name "CarrierConfigOverlay*.apk")
portCarrierConfigOverlay=$(find build/portrom/images/ -type f -name "CarrierConfigOverlay*.apk")
if [ -f "${baseCarrierConfigOverlay}" ] && [ -f "${portCarrierConfigOverlay}" ];then
    blue "Replacing [CarrierConfigOverlay.apk]"
    rm -rf ${portCarrierConfigOverlay}
    cp -rf ${baseCarrierConfigOverlay} $(dirname ${portCarrierConfigOverlay})
else
    cp -rf ${baseCarrierConfigOverlay} build/portrom/images/my_product/overlay/
fi

#{
    # FIXME A16 crash with AndroidRuntime:     at com.android.server.display.feature.panel.OplusFeatureDCBacklight.applyApolloDCMode(OplusFeatureDCBacklight.java:300)
    #echo "persist.brightness.apollo=1"

#} >> build/portrom/images/my_product/etc/sumit/build.prop

if [[ $regionmark == "CN" ]];then
     echo "ro.oplus.display.brightness.min_settings.rm=1,1,25,4.0,0" >> build/portrom/images/my_product/etc/splus/build.prop
 fi

 if [[ -d build/baserom/images/my_product/etc/vibrator ]];then
    rm -rfv build/portrom/images/my_product/etc/vibrator
    cp -rfv build/baserom/images/my_product/etc/vibrator build/portrom/images/my_product/etc/
fi

echo "import /mnt/vendor/my_product/etc/splus/build.prop" >> build/portrom/images/my_product/build.prop

blue "Adding Sumit.prop system"
sed -i -e '$a\'$'\n''persist.sys.disable_rescue=true' build/portrom/images/system/system/build.prop
cp 12p/sumit.prop build/portrom/images/product/etc/
echo "import /product/etc/sumit.prop" >> build/portrom/images/system/system/build.prop

sourceAONService=$(find build/baserom/images/my_product -type d -name "AONService")

if [[ -d "$sourceAONService" ]]; then
    targetAONService=$(find build/portrom/images/my_product -type d -name "AONService")
    if [[ -d "$targetAONService" ]]; then
        rm -rfv $targetAONService/* 
        cp -rfv $sourceAONService/* $targetAONService/
    else
        cp -rfv $sourceAONService build/portrom/images/my_product/app/
    fi
fi

#Unlock animated posts for your Moments feed.
cp -rf build/portrom/images/system_ext/etc/Multimedia_Daemon_List.xml  tmp/

xmlstarlet ed -u '//wechat-livephoto/name[text()="com.tencent.mm"]/following-sibling::attribute[1]' -v "all" tmp/Multimedia_Daemon_List.xml > build/portrom/images/system_ext/etc/Multimedia_Daemon_List.xml

# Fix atfwd@2.0.policy 
atfwd_policy_file=$(find build/portrom/images/vendor/ -name "atfwd@2.0.policy" -print -quit)

if [ -n "$atfwd_policy_file" ]; then
  echo "Found policy file: $atfwd_policy_file"
  for prop in getid gettid setpriority; do
    if ! grep -q "${prop}: 1" "$atfwd_policy_file"; then
      echo "${prop}: 1" >> "$atfwd_policy_file"
    else
      blue "⚙️  Already contains ${prop}: 1"
    fi
  done
else
  blue "❌ No atfwd@2.0.policy found."
fi

if [[ ${port_android_version} == 17 ]]; then
    blue "Android 17 compatibility fixes (Commit 1)"
    mkdir -p build/diagnostics/a17-compat/originals

    # qspm seccomp: allow renameat2
    qspm_policy="build/portrom/images/vendor/etc/seccomp_policy/qspm.policy"
    if [[ -f "${qspm_policy}" ]]; then
        [[ -f build/diagnostics/a17-compat/originals/qspm.policy ]] || cp -p "${qspm_policy}" build/diagnostics/a17-compat/originals/qspm.policy
        if ! grep -qxF "renameat2: 1" "${qspm_policy}"; then
            if grep -qxF "renameat: 1" "${qspm_policy}"; then
                sed -i '/^renameat: 1$/a renameat2: 1' "${qspm_policy}"
            else
                echo "renameat2: 1" >> "${qspm_policy}"
            fi
        fi
        [[ $(grep -cFx "renameat2: 1" "${qspm_policy}") -eq 1 ]] || { error "Invalid renameat2 rule count in qspm.policy"; exit 1; }
        green "qspm allows renameat2"
    else
        yellow "qspm.policy not found; skipping qspm fix"
    fi

    # Wi-Fi RRO: set config_wifiChannelUtilizationOverrideEnabled=true
    #wifi_rro="build/portrom/images/system_ext/overlay/OplusWifiResource.apk"
    #framework_res="build/portrom/images/system/system/framework/framework-res.apk"
    #oplus_framework_res="build/portrom/images/system_ext/framework/oplus-framework-res.apk"
    #if [[ -f "${wifi_rro}" ]] && [[ -f "${framework_res}" ]] && [[ -f "${oplus_framework_res}" ]]; then
    #    [[ -f build/diagnostics/a17-compat/originals/OplusWifiResource.apk ]] || cp -p "${wifi_rro}" build/diagnostics/a17-compat/originals/OplusWifiResource.apk
    #    if otatools/bin/aapt2 dump resources "${wifi_rro}" 2>/dev/null | awk '/bool\/config_wifiChannelUtilizationOverrideEnabled/{seen=1;next} seen && /^[[:space:]]*resource /{exit} seen && /^[[:space:]]*\(\)[[:space:]]+true[[:space:]]*$/{found=1;exit} END{exit(found?0:1)}'; then
    #        blue "OplusWifiResource.apk already compatible"
    #    else
    #        a17_tmp=$(mktemp -d "${TMPDIR:-tmp}/a17-wifi.XXXXXX")
    #        mkdir -p "${a17_tmp}/framework"
    #        java -jar bin/apktool/apktool.jar if -p "${a17_tmp}/framework" "${framework_res}" || { error "Failed to install framework-res"; exit 1; }
    #        java -jar bin/apktool/apktool.jar if -p "${a17_tmp}/framework" "${oplus_framework_res}" || { error "Failed to install oplus-framework-res"; exit 1; }
    #        java -jar bin/apktool/apktool.jar d -f -p "${a17_tmp}/framework" -o "${a17_tmp}/OplusWifiResource" "${wifi_rro}" || { error "Failed to decode OplusWifiResource"; exit 1; }
    #        bool_file=$(grep -R -l --include="bools.xml" "config_wifiChannelUtilizationOverrideEnabled" "${a17_tmp}/OplusWifiResource/res" 2>/dev/null | head -n 1)
    #        [[ -n "${bool_file}" ]] || { error "RRO bool not found"; exit 1; }
    #        sed -E -i 's#(<bool[[:space:]]+name="config_wifiChannelUtilizationOverrideEnabled">)[^<]*(</bool>)#\1true\2#' "${bool_file}"
    #        grep -Eq '<bool[[:space:]]+name="config_wifiChannelUtilizationOverrideEnabled">true</bool>' "${bool_file}" || { error "Failed to set Wi-Fi bool"; exit 1; }
    #        java -jar bin/apktool/apktool.jar b -f -p "${a17_tmp}/framework" -o "${a17_tmp}/OplusWifiResource-unsigned.apk" "${a17_tmp}/OplusWifiResource" || { error "Failed to rebuild OplusWifiResource"; exit 1; }
    #        otatools/bin/apksigner sign --in "${a17_tmp}/OplusWifiResource-unsigned.apk" --out "${a17_tmp}/OplusWifiResource-signed.apk" --key otatools/key/testkey.pk8 --cert otatools/key/testkey.x509.pem --v1-signing-enabled true --v2-signing-enabled true --v3-signing-enabled true || { error "Failed to sign OplusWifiResource"; exit 1; }
    #        otatools/bin/apksigner verify --verbose "${a17_tmp}/OplusWifiResource-signed.apk" || { error "Signature verification failed"; exit 1; }
    #        cp -p "${a17_tmp}/OplusWifiResource-signed.apk" "${wifi_rro}"
    #        green "OplusWifiResource.apk rebuilt and signed"
    #        rm -rf "${a17_tmp}"
    #    fi
    #else
    #    yellow "Missing RRO or framework resources; skipping Wi-Fi RRO fix"
    #fi
fi


#super_computing=$(find build/portrom/images/my_product -name "string_super_computing*")
#if [[ ! -f $super_computing ]];then
#   cp -rf 12p/common/super_computing/* build/portrom/images/my_product/etc/
#fi


# Remove AVB verification
blue "Disable avb verification."
disable_avb_verify build/portrom/images/

# Data encryption
remove_data_encrypt=$(grep "remove_data_encryption" bin/port_config |cut -d '=' -f 2)
if [[ ${remove_data_encrypt} == "true" ]];then
    DECRYPTRD="-DECRYPTED"
    blue "Remove data encryption"
    for fstab in $(find build/portrom/images -type f -name "fstab.*");do
        blue "Target: $fstab"
        sed -i "s/,fileencryption=aes-256-xts:aes-256-cts:v2+inlinecrypt_optimized+wrappedkey_v0//g" $fstab
        sed -i "s/,fileencryption=aes-256-xts:aes-256-cts:v2+emmc_optimized+wrappedkey_v0//g" $fstab
        sed -i "s/,fileencryption=aes-256-xts:aes-256-cts:v2//g" $fstab
        sed -i "s/,metadata_encryption=aes-256-xts:wrappedkey_v0//g" $fstab
        sed -i "s/,fileencryption=aes-256-xts:wrappedkey_v0//g" $fstab
        sed -i "s/,metadata_encryption=aes-256-xts//g" $fstab
        sed -i "s/,fileencryption=aes-256-xts//g" $fstab
        sed -i "s/,fileencryption=ice//g" $fstab
        sed -i "s/fileencryption/encryptable/g" $fstab
    done
fi

echo "${pack_type}">fstype.txt

# === Calculate superSize ===
if [[ $super_extended == true ]]; then
    if [[ -f "bin/getSuperSize.sh" ]]; then
        if [[ -n "${base_product_device:-}" ]]; then
            superSize=$(bash bin/getSuperSize.sh "${base_product_device}" 2>/dev/null)
        else
            superSize=11190403072
        fi
    fi
fi

# === ADD THIS FALLBACK ===
if [[ -z "${superSize:-}" ]] || ! [[ "$superSize" =~ ^[0-9]+$ ]]; then
    superSize=11190403072
    yellow "superSize not set, using default: $superSize"
fi

green "Super image size: ${superSize} bytes ($((superSize/1024/1024/1024))GB)"
green "Packing img"
for pname in ${super_list};do
    if [ -d "build/portrom/images/$pname" ];then
        if [[ "$OSTYPE" == "darwin"* ]];then
            thisSize=$(find build/portrom/images/${pname} | xargs stat -f%z | awk ' {s+=$1} END { print s }' )
        else
            thisSize=$(du -sb build/portrom/images/${pname} |tr -cd 0-9)
        fi
        blue "Packing [${pname}.img] with [$pack_type] filesystem"
        python3 bin/fspatch.py build/portrom/images/${pname} build/portrom/images/config/${pname}_fs_config
        python3 bin/contextpatch.py build/portrom/images/${pname} build/portrom/images/config/${pname}_file_contexts
        mkfs.erofs -zlz4hc,9 --mount-point ${pname} --fs-config-file build/portrom/images/config/${pname}_fs_config --file-contexts build/portrom/images/config/${pname}_file_contexts -T 1648635685 build/portrom/images/${pname}.img build/portrom/images/${pname}
        if [ -f "build/portrom/images/${pname}.img" ];then
            green "Packing [${pname}.img] successfully with [erofs] format"
            #rm -rf build/portrom/images/${pname}
        else
            error "Failed to pack [${pname}]"
            exit 1
        fi
        unset fsType
        unset thisSize
    fi
done


rm fstype.txt

if [[ ${port_vendor_brand} == "realme" ]];then
    os_type="RealmeUI"
else
    os_type="ColorOS"
fi
rom_version=$(cat build/portrom/images/my_manifest/build.prop | grep "ro.build.display.id=" |  awk 'NR==1' | cut -d "=" -f2 | cut -d "(" -f1)
for img in $(find build/baserom/ -type f -name "vbmeta*.img");do
    blue "Disable vbmeta verify: $img"
    python3 bin/patch-vbmeta.py ${img} > /dev/null 2>&1
done
if [[ -f 12p/${base_product_device}/recovery.img ]]; then
  cp -rfv 12p/${base_product_device}/recovery.img build/baserom/images/
fi

if [[ -f 12p/${base_product_device}/vendor_boot.img ]]; then
  cp -rfv 12p/${base_product_device}/vendor_boot.img build/baserom/images/
fi

if [[ -f 12p/${base_product_device}/abl.img ]]; then
  cp -rfv 12p/${base_product_device}/abl.img build/portrom/images/
fi

if [[ -f 12p/${base_product_device}/odm.img ]]; then
  cp -rfv 12p/${base_product_device}/odm.img build/portrom/images/
fi

if [[ -f 12p/${base_product_device}/tz.img ]]; then
  cp -rfv 12p/${base_product_device}/tz.img build/baserom/images/
fi

if [[ -f 12p/${base_product_device}/keymaster.img ]]; then
  cp -rfv 12p/${base_product_device}/keymaster.img build/baserom/images/
fi

if [[ $is_ab_device == true ]]; then
    if [[ ! -f build/portrom/images/my_preload.img ]];then
        cp -rfv 12p/my_preload_empty.img build/portrom/images/my_preload.img
    fi
    if [[ ! -f build/portrom/images/my_company.img ]];then
        cp -rfv 12p/my_company_empty.img build/portrom/images/my_company.img
    fi
elif [[ $is_ab_device == false ]];then
    rm -rf build/portrom/images/my_company.img
    rm -rf build/portrom/images/my_preload.img
fi

pack_timestamp=$(date +"%m%d%H%M")
if [[ $pack_method == "stock" ]];then
    rm -rf out/target/product/${base_product_device}/
    mkdir -p out/target/product/${base_product_device}/IMAGES
    mkdir -p out/target/product/${base_product_device}/META
    for part in SYSTEM SYSTEM_EXT PRODUCT VENDOR ODM; do
        mkdir -p out/target/product/${base_product_device}/$part
    done
    mv -fv build/portrom/images/*.img out/target/product/${base_product_device}/IMAGES/
    if [[ -d build/baserom/firmware-update ]];then
        bootimg=$(find build/baserom/ -name "boot.img")
        cp -rf $bootimg out/target/product/${base_product_device}/IMAGES/
    else
        if [[ -f build/baserom/images/init_boot-kernelsu.img ]];then
            mv build/baserom/images/init_boot-kernelsu.img build/baserom/images/init_boot.img
        fi
        mv -fv build/baserom/images/*.img out/target/product/${base_product_device}/IMAGES/
    fi

    if [[ -d "12p/${base_product_device}" ]];then

        ksu_bootimg_file=$(find "12p/${base_product_device}/" -type f \( -name "*boot_ksu.img" -o -name "*boot_custom.img" -o -name "*boot_noksu.img" \) | head -n 1)
        dtbo_file=$(find "12p/${base_product_device}/" -type f \( -name "*dtbo_ksu.img" -o -name "*dtbo_custom.img" -o -name "*dtbo_noksu.img" \) | head -n 1)
        vendor_boot_file=$(find "12p/${base_product_device}/" -type f -name "vendor_boot.img" | head -n 1)

        if [ -n "$ksu_bootimg_file" ];then
            mv -fv "$ksu_bootimg_file" "out/target/product/${base_product_device}/IMAGES/boot.img"
        else
            spoof_bootimg "out/target/product/${base_product_device}/IMAGES/boot.img"
        fi

        if [ -n "$dtbo_file" ];then
            mv -fv "$dtbo_file" "out/target/product/${base_product_device}/IMAGES/dtbo.img"
        fi

        if [ -n "$vendor_boot_file" ];then
             cp -fv "$vendor_boot_file" "out/target/product/${base_product_device}/IMAGES/vendor_boot.img"
        fi
    fi
    rm -rf out/target/product/${base_product_device}/META/ab_partitions.txt
    rm -rf out/target/product/${base_product_device}/META/update_engine_config.txt
    rm -rf out/target/product/${base_product_device}/target-file.zip
    for part in out/target/product/${base_product_device}/IMAGES/*.img; do
        partname=$(basename "$part" .img)
        echo $partname >> out/target/product/${base_product_device}/META/ab_partitions.txt
        if echo $super_list | grep -q -w "$partname"; then
            super_list_info+="$partname "
            otatools/bin/map_file_generator $part ${part%.*}.map
        fi
    done 
    rm -rf out/target/product/${base_product_device}/META/dynamic_partitions_info.txt
    let groupSize=superSize-1048576
    {
        echo "super_partition_size=$superSize"
        echo "super_partition_groups=qti_dynamic_partitions"
        echo "super_qti_dynamic_partitions_group_size=$groupSize"
        echo "super_qti_dynamic_partitions_partition_list=$super_list_info"
        echo "virtual_ab=true"
        echo "virtual_ab_compression=true"
    } >> out/target/product/${base_product_device}/META/dynamic_partitions_info.txt

    {
        echo "default_system_dev_certificate=key/testkey"
        echo "recovery_api_version=3"
        echo "fstab_version=2"
        echo "ab_update=true"
     } >> out/target/product/${base_product_device}/META/misc_info.txt
    
    {
        echo "PAYLOAD_MAJOR_VERSION=2"
        echo "PAYLOAD_MINOR_VERSION=8"
    } >> out/target/product/${base_product_device}/META/update_engine_config.txt

    if [[ "$is_ab_device" == false ]];then
        sed -i "/ab_update=true/d" out/target/product/${base_product_device}/META/misc_info.txt
        {
            echo "blockimgdiff_versions=3,4"
            echo "use_dynamic_partitions=true"
            echo "dynamic_partition_list=$super_list_info"
            echo "super_partition_groups=qti_dynamic_partitions"
            echo "super_qti_dynamic_partitions_group_size=$superSize"
            echo "super_qti_dynamic_partitions_partition_list=$super_list_info"
            echo "board_uses_vendorimage=true"
            echo "cache_size=402653184"

        } >> out/target/product/${base_product_device}/META/misc_info.txt
        mkdir -p out/target/product/${base_product_device}/OTA/bin
        for part in MY_PRODUCT MY_BIGBALL MY_CARRIER MY_ENGINEERING MY_HEYTAP MY_MANIFEST MY_REGION MY_STOCK;do
            mkdir -p out/target/product/${base_product_device}/$part
        done

        if [[ -f 12p/${base_product_device}/OTA/bin/updater ]];then
            cp -rf 12p/${base_product_device}/OTA/bin/updater out/target/product/${base_product_device}/OTA/bin
        else
            cp -rf 12p/common/non-ab/OTA/updater out/target/product/${base_product_device}/OTA/bin
        fi
        if [[ -d build/baserom/firmware-update ]];then
            cp -rf build/baserom/firmware-update out/target/product/${base_product_device}/
        elif find build/baserom/ -type f \( -name "*.elf" -o -name "*.mdn" -o -name "*.bin" \) | grep -q .; then
            for firmware in $(find build/baserom/ -type f \( -name "*.elf" -o -name "*.mdn" -o -name "*.bin" \));do
                mv  -rfv $firmware out/target/product/${base_product_device}/firmware-update
            done
            bootimg=$(find build/baserom/ -name "boot.img")
            dtboimg=$(find build/baserom/images -name "dtbo.img")
            vbmetaimg=$(find build/baserom/ -name "vbmeta.img")
            vbmeta_systemimg=$(find build/baserom/ -name "vbmeta_system.img")
            cp -rf $bootimg out/target/product/${base_product_device}/IMAGES/
            cp -rf $dtboimg out/target/product/${base_product_device}/firmware-update
            cp -rf $vbmetaimg out/target/product/${base_product_device}/firmware-update
            cp -rf $vbmeta_systemimg out/target/product/${base_product_device}/firmware-update
        fi

        if [[ -d build/baserom/storage-fw ]];then
            cp -rf build/baserom/storage-fw out/target/product/${base_product_device}/
            cp -rf build/baserom/ffu_tool out/target/product/${base_product_device}/storage-fw
        else
            cp -rf build/baserom/ffu_tool out/target/product/${base_product_device}/
    fi

        export OUT=$(pwd)/out/target/product/${base_product_device}/
        if [[ -f 12p/${base_product_device}/releasetools.py ]];then
            cp -rf 12p/${base_product_device}/releasetools.py out/target/product/${base_product_device}/META/
        else
            cp -rf 12p/common/releasetools.py out/target/product/${base_product_device}/META/
        fi

        mkdir -p out/target/product/${base_product_device}/RECOVERY/RAMDISK/etc/
        if [[ -f 12p/${base_product_device}/recovery.fstab ]];then
            cp -rf 12p/${base_product_device}/recovery.fstab out/target/product/${base_product_device}/RECOVERY/RAMDISK/etc/
        else
            cp -rf 12p/common/recovery.fstab out/target/product/${base_product_device}/RECOVERY/RAMDISK/etc/
        fi
    fi
    declare -A prop_paths=(
    ["system"]="SYSTEM"
    ["product"]="PRODUCT"
    ["system_ext"]="SYSTEM_EXT"
    ["vendor"]="VENDOR"
    ["my_manifest"]="ODM"
    
    )

    for dir in "${!prop_paths[@]}"; do
        prop_file=$(find "build/portrom/images/$dir" -type f -name "build.prop" -not -path "*/system_dlkm/*" -not -path "*/odm_dlkm/*" -print -quit)
        if [ -n "$prop_file" ]; then
            cp "$prop_file" "out/target/product/${base_product_device}/${prop_paths[$dir]}/"
        fi
    done
    target_folder=${rom_version#*_}
    pushd otatools
    export PATH=$(pwd)/bin/:$PATH
    mkdir -p ${work_dir}/out/$target_folder
    ./bin/ota_from_target_files --max_threads=$(nproc) --enable_zucchini=false --enable_lz4diff=false ${work_dir}/out/target/product/${base_product_device}/ ${work_dir}/out/${base_product_device}-ota_full-${port_rom_version}-user-${port_android_version}.0.zip
    popd
    ziphash=$(md5sum out/${base_product_device}-ota_full-${port_rom_version}-user-${port_android_version}.0.zip |head -c 10)
    mv -f out/${base_product_device}-ota_full-${port_rom_version}-user-${port_android_version}.0.zip out/$target_folder/ota_full-${rom_version}-${port_product_model}-${pack_timestamp}-$regionmark-${portrom_version_security_patch}-${ziphash}.zip
    blue "打包完成： out/$target_folder/ota_full-${rom_version}-${port_product_model}-${pack_timestamp}-$regionmark-${portrom_version_security_patch}-${ziphash}.zip"
else
   if [[ $is_ab_device == true ]]; then
        # Pack super.img
        blue "Packing super.img for V-AB device"
        lpargs="-F --virtual-ab --output build/portrom/images/super.img --metadata-size 65536 --super-name super --metadata-slots 3 --device super:$superSize --group=qti_dynamic_partitions_a:$superSize --group=qti_dynamic_partitions_b:$superSize"

        for pname in ${super_list};do
            if [ -f "build/portrom/images/${pname}.img" ];then
                subsize=$(du -sb build/portrom/images/${pname}.img |tr -cd 0-9)
                green "Super sub-partition [$pname] size: [$subsize]"
                args="--partition ${pname}_a:none:${subsize}:qti_dynamic_partitions_a --image ${pname}_a=build/portrom/images/${pname}.img --partition ${pname}_b:none:0:qti_dynamic_partitions_b"
                lpargs="$lpargs $args"
                unset subsize
                unset args
            fi
        done
    else
        blue "Packing super.img for A-only device"
        lpargs="-F --output build/portrom/images/super.img --metadata-size 65536 --super-name super --metadata-slots 2 --block-size 4096 --device super:$superSize --group=qti_dynamic_partitions:$superSize"
        for pname in ${super_list};do
            if [ -f "build/portrom/images/${pname}.img" ];then
                if [[ "$OSTYPE" == "darwin"* ]];then
                subsize=$(find build/portrom/images/${pname}.img | xargs stat -f%z | awk ' {s+=$1} END { print s }')
                else
                    subsize=$(du -sb build/portrom/images/${pname}.img |tr -cd 0-9)
                fi
                green "Super sub-partition [$pname] size: [$subsize]"
                args="--partition ${pname}:none:${subsize}:qti_dynamic_partitions --image ${pname}=build/portrom/images/${pname}.img"
                lpargs="$lpargs $args"
                unset subsize
                unset args
            fi
        done
    fi
    lpmake $lpargs
    if [ -f "build/portrom/images/super.img" ];then
        green "Packing super.img done."
    else
        error "Unable to pack super.img."
        exit 1
    fi
    #for pname in ${super_list};do
    #    rm -rf build/portrom/images/${pname}.img
    #done


    blue "Compressing super.img"
    zstd build/portrom/images/super.img -o build/portrom/super.zst

    blue "Generating flashing script"

    mkdir -p out/${os_type}_${rom_version}/META-INF/com/google/android/   
    mkdir -p out/${os_type}_${rom_version}/firmware-update
    mkdir -p out/${os_type}_${rom_version}/bin/windows/
    cp -rf bin/flash/platform-tools-windows/* out/${os_type}_${rom_version}/bin/windows/
    cp -rf bin/flash/windows_flash_script.bat out/${os_type}_${rom_version}/
    cp -rf bin/flash/mac_linux_flash_script.sh out/${os_type}_${rom_version}/
    cp -rf bin/flash/zstd out/${os_type}_${rom_version}/META-INF/
    mv -f build/portrom/*.zst out/${os_type}_${rom_version}/
    if [[ -f 12p/${base_product_device}/update-binary ]];then
        cp -rf 12p/${base_product_device}/update-binary out/${os_type}_${rom_version}/META-INF/com/google/android/
    else
        cp -rf bin/flash/update-binary out/${os_type}_${rom_version}/META-INF/com/google/android/
    fi
    if [[ $is_ab_device = "false" ]];then
        mv -f build/baserom/firmware-update/*.img out/${os_type}_${rom_version}/firmware-update
        for fwimg in $(ls out/${os_type}_${rom_version}/firmware-update |cut -d "." -f 1 |grep -vE "super|cust|preloader");do
            if [[ $fwimg == *"xbl"* ]] || [[ $fwimg == *"dtbo"* ]] ;then
                # Warning: If wrong xbl img has been flashed, it will cause phone hard brick, so we just skip it with fastboot mode.
                continue

            elif [[ ${fwimg} == "BTFM" ]];then
                part="bluetooth"
            elif [[ ${fwimg} == "cdt_engineering" ]];then
                part="engineering_cdt"
            elif [[ ${fwimg} == "dspso" ]];then
                part="dsp"
            elif [[ ${fwimg} == "keymaster64" ]];then
                part="keymaster"
            elif [[ ${fwimg} == "qupv3fw" ]];then
                part="qupfw"
            elif [[ ${fwimg} == "static_nvbk" ]];then
                part="static_nvbk"
            else
                part=${fwimg}                
            fi

            sed -i "/REM firmware/a \\\bin\\\windows\\\fastboot.exe flash "${part}" firmware-update\/"${fwimg}".img" out/${os_type}_${rom_version}/windows_flash_script.bat
            sed -i "/# firmware/a fastboot flash "${part}" firmware-update\/"${fwimg}".img" out/${os_type}_${rom_version}/mac_linux_flash_script.sh
        done
        sed -i "/_b/d" out/${os_type}_${rom_version}/META-INF/com/google/android/update-binary
        sed -i "s/_a//g" out/${os_type}_${rom_version}/META-INF/com/google/android/update-binary
        sed -i '/^REM SET_ACTION_SLOT_A_BEGIN/,/^REM SET_ACTION_SLOT_A_END/d' out/${os_type}_${rom_version}/windows_flash_script.bat
        sed -i '/# SET_ACTION_SLOT_A_BEGIN/,/# SET_ACTION_SLOT_A_END/d' out/${os_type}_${rom_version}/mac_linux_flash_script.sh
    else
        mv -f build/baserom/images/*.img out/${os_type}_${rom_version}/firmware-update
        for fwimg in $(ls out/${os_type}_${rom_version}/firmware-update |cut -d "." -f 1 |grep -vE "super|cust|preloader");do
            if [[ $fwimg == *"xbl"* ]] || [[ $fwimg == *"dtbo"* ]] || [[ $fwimg == *"reserve"* ]] || [[ $fwimg == *"boot"* ]];then
                rm -rfv out/${os_type}_${rom_version}/firmware-update/*reserve*
                # Warning: If wrong xbl img has been flashed, it will cause phone hard brick, so we just skip it with fastboot mode.
                continue
            elif [[ $fwimg == "mdm_oem_stanvbk" ]] || [[ $fwimg == "spunvm" ]] ;then
                sed -i "/REM firmware/a \\\bin\\\windows\\\fastboot.exe flash "${fwimg}" firmware-update\/"${fwimg}".img" out/${os_type}_${rom_version}/windows_flash_script.bat
                sed -i "/\# firmware/a fastboot flash "${fwimg}" firmware-update\/"${fwimg}".img" out/${os_type}_${rom_version}/mac_linux_flash_script.sh
            elif [ "$(echo ${fwimg} |grep vbmeta)" != "" ];then
                sed -i "/REM firmware/a \\\bin\\\windows\\\fastboot.exe --disable-verity --disable-verification flash "${fwimg}"_b firmware-update\/"${fwimg}".img" out/${os_type}_${rom_version}/windows_flash_script.bat
                sed -i "/REM firmware/a \\\bin\\\windows\\\fastboot.exe --disable-verity --disable-verification flash "${fwimg}"_a firmware-update\/"${fwimg}".img" out/${os_type}_${rom_version}/windows_flash_script.bat
                sed -i "/\# firmware/a fastboot --disable-verity --disable-verification flash "${fwimg}"_b firmware-update\/"${fwimg}".img" out/${os_type}_${rom_version}/mac_linux_flash_script.sh
                sed -i "/\# firmware/a fastboot --disable-verity --disable-verification flash "${fwimg}"_a firmware-update\/"${fwimg}".img" out/${os_type}_${rom_version}/mac_linux_flash_script.sh
            else
                sed -i "/REM firmware/a \\\bin\\\windows\\\fastboot.exe flash "${fwimg}"_b firmware-update\/"${fwimg}".img" out/${os_type}_${rom_version}/windows_flash_script.bat
                sed -i "/REM firmware/a \\\bin\\\windows\\\fastboot.exe flash "${fwimg}"_a firmware-update\/"${fwimg}".img" out/${os_type}_${rom_version}/windows_flash_script.bat
                sed -i "/\# firmware/a fastboot flash "${fwimg}"_b firmware-update\/"${fwimg}".img" out/${os_type}_${rom_version}/mac_linux_flash_script.sh
                sed -i "/\# firmware/a fastboot flash "${fwimg}"_a firmware-update\/"${fwimg}".img" out/${os_type}_${rom_version}/mac_linux_flash_script.sh
            fi
        done
    fi

    sed -i "s/device_code/${base_product_device}/g" out/${os_type}_${rom_version}/windows_flash_script.bat
    sed -i "s/REGIONMARK/${regionmark}/g" out/${os_type}_${rom_version}/windows_flash_script.bat
    sed -i "s/device_code/${base_product_device}/g" out/${os_type}_${rom_version}/mac_linux_flash_script.sh
    sed -i "s/REGIONMARK/${regionmark}/g" out/${os_type}_${rom_version}/mac_linux_flash_script.sh
    sed -i "s/device_code/${base_product_device}/g" out/${os_type}_${rom_version}/META-INF/com/google/android/update-binary
    sed -i "s/REGIONMARK/${regionmark}/g" out/${os_type}_${rom_version}/META-INF/com/google/android/update-binary
    sed -i "s/portversion/${port_rom_version}/g" out/${os_type}_${rom_version}/META-INF/com/google/android/update-binary
    sed -i "s/baseversion/${base_rom_version}/g" out/${os_type}_${rom_version}/META-INF/com/google/android/update-binary
    sed -i "s/andVersion/${port_android_version}/g" out/${os_type}_${rom_version}/META-INF/com/google/android/update-binary
    sed -i "s/device_code/${base_product_device}/g" out/${os_type}_${rom_version}/META-INF/com/google/android/update-binary

    unix2dos out/${os_type}_${rom_version}/windows_flash_script.bat

    #disable vbmeta
    for img in $(find out/${os_type}_${rom_version}/ -type f -name "vbmeta*.img");do
        blue "Disable vbmeta verify: $img"
        python3 bin/patch-vbmeta.py ${img}
    done

    ksu_bootimg_file=$(find 12p/$base_product_device/ -type f -name "*boot_ksu.img")
    nonksu_bootimg_file=$(find 12p/$base_product_device/ -type f -name "*boot_noksu.img")
    custom_bootimg_file=$(find 12p/$base_product_device/ -type f -name "*boot_custom.img")

    if [[ -f $nonksu_bootimg_file ]];then
        nonksubootimg=$(basename "$nonksu_bootimg_file")
        mv -f $nonksu_bootimg_file out/${os_type}_${rom_version}/
        mv -f  12p/$base_product_device/dtbo_noksu.img out/${os_type}_${rom_version}/firmware-update/dtbo_noksu.img
        sed -i "s/boot_official.img/$nonksubootimg/g" out/${os_type}_${rom_version}/META-INF/com/google/android/update-binary
        sed -i "s/boot_official.img/$nonksubootimg/g" out/${os_type}_${rom_version}/windows_flash_script.bat
        sed -i "s/boot_official.img/$nonksubootimg/g" out/${os_type}_${rom_version}/mac_linux_flash_script.sh
        sed -i "s/dtbo.img/dtbo_noksu.img/g" out/${os_type}_${rom_version}/META-INF/com/google/android/update-binary
        sed -i "s/dtbo.img/dtbo_noksu.img/g" out/${os_type}_${rom_version}/windows_flash_script.bat
        sed -i "s/dtbo.img/dtbo_noksu.img/g" out/${os_type}_${rom_version}/mac_linux_flash_script.sh
        sed -i '/^REM OFFICAL_BOOT_START/,/^REM OFFICAL_BOOT_END/d' out/${os_type}_${rom_version}/windows_flash_script.bat
    else
        bootimg=$(find build/baserom/ out/${os_type}_${rom_version} -name "boot.img")
        mv -f $bootimg out/${os_type}_${rom_version}/boot_official.img
    fi

    if [[ -f "$ksu_bootimg_file" ]];then
        ksubootimg=$(basename "$ksu_bootimg_file")
        mv -f $ksu_bootimg_file out/${os_type}_${rom_version}/
        mv -f  12p/$base_product_device/dtbo_ksu.img out/${os_type}_${rom_version}/firmware-update/dtbo_ksu.img
        sed -i "s/boot_tv.img/$ksubootimg/g" out/${os_type}_${rom_version}/META-INF/com/google/android/update-binary
        sed -i "s/boot_tv.img/$ksubootimg/g" out/${os_type}_${rom_version}/windows_flash_script.bat
        sed -i "s/boot_tv.img/$ksubootimg/g" out/${os_type}_${rom_version}/mac_linux_flash_script.sh
        sed -i "s/dtbo_tv.img/dtbo_ksu.img/g" out/${os_type}_${rom_version}/META-INF/com/google/android/update-binary
        sed -i "s/dtbo_tv.img/dtbo_ksu.img/g" out/${os_type}_${rom_version}/windows_flash_script.bat
        sed -i "s/dtbo_tv.img/dtbo_ksu.img/g" out/${os_type}_${rom_version}/mac_linux_flash_script.sh
        sed -i '/^REM OFFICAL_BOOT_START/,/^REM OFFICAL_BOOT_END/d' out/${os_type}_${rom_version}/windows_flash_script.bat
        
    elif [[ -f "$custom_bootimg_file" ]];then
        custombootimg=$(basename "$custom_bootimg_file")
        mv -f $custom_bootimg_file out/${os_type}_${rom_version}/
        mv -f  12p/$base_product_device/dtbo_custom.img out/${os_type}_${rom_version}/firmware-update/dtbo_custom.img
        sed -i "s/boot_tv.img/$custombootimg/g" out/${os_type}_${rom_version}/META-INF/com/google/android/update-binary
        sed -i "s/boot_tv.img/$custombootimg/g" out/${os_type}_${rom_version}/windows_flash_script.bat
        sed -i "s/boot_tv.img/$custombootimg/g" out/${os_type}_${rom_version}/mac_linux_flash_script.sh
        sed -i "s/dtbo_tv.img/dtbo_custom.img/g" out/${os_type}_${rom_version}/META-INF/com/google/android/update-binary
        sed -i "s/dtbo_tv.img/dtbo_custom.img/g" out/${os_type}_${rom_version}/windows_flash_script.bat
        sed -i "s/dtbo_tv.img/dtbo_custom.img/g" out/${os_type}_${rom_version}/mac_linux_flash_script.sh
        
    fi

    find out/${os_type}_${rom_version} |xargs touch
    pushd out/${os_type}_${rom_version}/ >/dev/null || exit
    zip -r ${os_type}_${rom_version}.zip ./*
    mv ${os_type}_${rom_version}.zip ../
    popd >/dev/null || exit
    pack_timestamp=$(date +"%m%d%H%M")
    hash=$(md5sum out/${os_type}_${rom_version}.zip |head -c 10)
    if [[ $pack_type == "EROFS" ]] && [[ -f out/${os_type}_${rom_version}/$ksubootimg ]];then
        pack_type="ROOT_"${pack_type}
    fi
    mv out/${os_type}_${rom_version}.zip out/${os_type}_${rom_version}_${hash}_${port_product_model}_${pack_timestamp}_${pack_type}.zip
    green "Porting completed"    
    green "Output: "
    green "$(pwd)/out/${os_type}_${rom_version}_${hash}_${port_product_model}_${pack_timestamp}_${pack_type}.zip"
fi
