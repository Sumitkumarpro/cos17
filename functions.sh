#!/bin/bash

# Define color output function
error() {
    if [ "$#" -eq 2 ]; then
        if [[ "$LANG" == zh_CN* ]]; then
            echo -e \[$(date +%m%d-%T)\] "\033[1;31m"$1"\033[0m"
        elif [[ "$LANG" == en* ]]; then
            echo -e \[$(date +%m%d-%T)\] "\033[1;31m"$2"\033[0m"
        else
            echo -e \[$(date +%m%d-%T)\] "\033[1;31m"$2"\033[0m"
        fi
    elif [ "$#" -eq 1 ]; then
        echo -e \[$(date +%m%d-%T)\] "\033[1;31m"$1"\033[0m"
    else
        echo "Usage: error <Chinese> <English>"
    fi
}

yellow() {
    if [ "$#" -eq 2 ]; then
        if [[ "$LANG" == zh_CN* ]]; then
            echo -e \[$(date +%m%d-%T)\] "\033[1;33m"$1"\033[0m"
        elif [[ "$LANG" == en* ]]; then
            echo -e \[$(date +%m%d-%T)\] "\033[1;33m"$2"\033[0m"
        else
            echo -e \[$(date +%m%d-%T)\] "\033[1;33m"$2"\033[0m"
        fi
    elif [ "$#" -eq 1 ]; then
        echo -e \[$(date +%m%d-%T)\] "\033[1;33m"$1"\033[0m"
    else
        echo "Usage: yellow <Chinese> <English>"
    fi
}

blue() {
    if [ "$#" -eq 2 ]; then
        if [[ "$LANG" == zh_CN* ]]; then
            echo -e \[$(date +%m%d-%T)\] "\033[1;34m"$1"\033[0m"
        elif [[ "$LANG" == en* ]]; then
            echo -e \[$(date +%m%d-%T)\] "\033[1;34m"$2"\033[0m"
        else
            echo -e \[$(date +%m%d-%T)\] "\033[1;34m"$2"\033[0m"
        fi
    elif [ "$#" -eq 1 ]; then
        echo -e \[$(date +%m%d-%T)\] "\033[1;34m"$1"\033[0m"
    else
        echo "Usage: blue <Chinese> <English>"
    fi
}

green() {
    if [ "$#" -eq 2 ]; then
        if [[ "$LANG" == zh_CN* ]]; then
            echo -e \[$(date +%m%d-%T)\] "\033[1;32m"$1"\033[0m"
        elif [[ "$LANG" == en* ]]; then
            echo -e \[$(date +%m%d-%T)\] "\033[1;32m"$2"\033[0m"
        else
            echo -e \[$(date +%m%d-%T)\] "\033[1;32m"$2"\033[0m"
        fi
    elif [ "$#" -eq 1 ]; then
        echo -e \[$(date +%m%d-%T)\] "\033[1;32m"$1"\033[0m"
    else
        echo "Usage: green <Chinese> <English>"
    fi
}

# Check for the existence of the requirements command, proceed if it exists, or abort otherwise.
exists() {
    command -v "$1" > /dev/null 2>&1
}

abort() {
    error "--> Missing $1 abort! please run ./setup.sh first (sudo is required on Linux system)"
    error "--> 命令 $1 缺失!请重新运行setup.sh (Linux系统sudo ./setup.sh)"
    exit 1
}

check() {
    for b in "$@"; do
        exists "$b" || abort "$b"
    done
}

shopt -s expand_aliases
if [[ "$OSTYPE" == "darwin"* ]]; then
    yellow "检测到Mac，设置alias" "macOS detected,setting alias"
    alias sed=gsed
    alias tr=gtr
    alias grep=ggrep
    alias du=gdu
    alias date=gdate
    alias stat=gstat
    alias find=gfind
fi

# Replace Smali code in an APK or JAR file, without supporting resource patches.
# $1: Target APK/JAR file
# $2: Target Smali file (supports relative paths for Smali files)
# $3: Value to be replaced
# $4: Replacement value
patch_smali() {
    if [[ $is_eu_rom == "true" ]]; then
       SMALI_COMMAND="java -jar bin/apktool/smali-3.0.5.jar"
       BAKSMALI_COMMAND="java -jar bin/apktool/baksmali-3.0.5.jar" 
    else
       SMALI_COMMAND="java -jar bin/apktool/smali.jar"
       BAKSMALI_COMMAND="java -jar bin/apktool/baksmali.jar"
    fi
    targetfilefullpath=$(find build/portrom/images -type f -name $1)
    if [ -f $targetfilefullpath ];then
        targetfilename=$(basename $targetfilefullpath)
        yellow "正在修改 $targetfilename" "Modifying $targetfilename"
        foldername=${targetfilename%.*}
        rm -rf tmp/$foldername/
        mkdir -p tmp/$foldername/
        cp -rf $targetfilefullpath tmp/$foldername/
        7z x -y tmp/$foldername/$targetfilename *.dex -otmp/$foldername >/dev/null
        for dexfile in tmp/$foldername/*.dex;do
            smalifname=${dexfile%.*}
            smalifname=$(echo $smalifname | cut -d "/" -f 3)
            ${BAKSMALI_COMMAND} d --api ${port_android_sdk} ${dexfile} -o tmp/$foldername/$smalifname 2>&1 || error " Baksmaling 失败" "Baksmaling failed"
        done
        if [[ $2 == *"/"* ]];then
            targetsmali=$(find tmp/$foldername/*/$(dirname $2) -type f -name $(basename $2))
        else
            targetsmali=$(find tmp/$foldername -type f -name $2)
        fi
        if [ -f $targetsmali ];then
            smalidir=$(echo $targetsmali |cut -d "/" -f 3)
            yellow "I: 开始patch目标 ${smalidir}" "Target ${smalidir} Found"
            search_pattern=$3
            replacement_pattern=$4
            if [[ $5 == 'regex' ]];then
                 sed -i "/${search_pattern}/c\\${replacement_pattern}" $targetsmali
            else
            sed -i "s/$search_pattern/$replacement_pattern/g" $targetsmali
            fi
            ${SMALI_COMMAND} a --api ${port_android_sdk} tmp/$foldername/${smalidir} -o tmp/$foldername/${smalidir}.dex > /dev/null 2>&1 || error " Smaling 失败" "Smaling failed"
            pushd tmp/$foldername/ >/dev/null || exit
            7z a -y -mx0 -tzip $targetfilename ${smalidir}.dex  > /dev/null 2>&1 || error "修改$targetfilename失败" "Failed to modify $targetfilename"
            popd >/dev/null || exit
            yellow "修补$targetfilename 完成" "Fix $targetfilename completed"
            if [[ $targetfilename == *.apk ]]; then
                yellow "检测到apk，进行zipalign处理。。" "APK file detected, initiating ZipAlign process..."
                rm -rf ${targetfilefullpath}

                # Align modified APKs, to avoid error "Targeting R+ (version 30 and above) requires the resources.arsc of installed APKs to be stored uncompressed and aligned on a 4-byte boundary" 
                zipalign -p -f -v 4 tmp/$foldername/$targetfilename ${targetfilefullpath} > /dev/null 2>&1 || error "zipalign错误，请检查原因。" "zipalign error,please check for any issues"
                yellow "apk zipalign处理完成" "APK ZipAlign process completed."
                yellow "开始apksigner签名" "ApkSigner signing.."
                apksigner sign -v --key otatools/key/testkey.pk8 --cert otatools/key/testkey.x509.pem ${targetfilefullpath}
                apksigner verify -v ${targetfilefullpath}
                yellow "复制APK到目标位置：${targetfilefullpath}" "Copying APK to target ${targetfilefullpath}"
            else
                yellow "复制修改文件到目标位置：${targetfilefullpath}" "Copying file to target ${targetfilefullpath}"
                cp -rf tmp/$foldername/$targetfilename ${targetfilefullpath}
            fi
        fi
    else
        error "Failed to find $1,please check it manually".
    fi
}

# Check if a property is available
is_property_exists () {
    if [ $(grep -c "$1" "$2") -ne 0 ]; then
        return 0
    else
        return 1
    fi
}

extract_partition() {
    part_img=$1
    part_name=$(basename ${part_img})
    target_dir=$2
    if [[ -f ${part_img} ]];then 
        if [[ $($tools_dir/gettype -i ${part_img} ) == "ext" ]];then
            blue "[ext] 正在分解${part_name}" "[ext] Extracting ${part_name} "
            python3 bin/imgextractor/imgextractor.py ${part_img} ${target_dir}  || { error "分解 ${part_name} 失败" "Extracting ${part_name} failed."; exit 1; }
            green "[ext]分解[${part_name}] 完成" "[ext] ${part_name} extracted."
            rm -rf ${part_img}      
        elif [[ $($tools_dir/gettype -i ${part_img}) == "erofs" ]]; then
            blue "[erofs] 正在分解${part_name} " "[erofs] Extracting ${part_name} "
            extract.erofs -x -i ${part_img}  -o $target_dir > /dev/null 2>&1 || { error "分解 ${part_name} 失败" "Extracting ${part_name} failed." ; exit 1; }
            green "[erofs] 分解[${part_name}] 完成" "[erofs] ${part_name} extracted."
            rm -rf ${part_img}
        else
            error "无法识别img文件类型，请检查" "Unable to handle img, exit."
            exit 1
        fi
    fi    
}

disable_avb_verify() {
    fstab=$(find $1 -name "fstab*")
    if [[ $fstab == "" ]];then
        error "未找到 fstab 文件！" "No fstab found!"
        sleep 5
    else
        blue "禁用 AVB 验证中..." "Disabling AVB verification...."
        for file in $fstab; do
            sed -i 's/,avb.*system//g' $file
            sed -i 's/,avb,/,/g' $file
            sed -i 's/,avb=.*a,/,/g' $file
            sed -i 's/,avb_keys.*key//g' $file
            if [[ "${pack_type}" == "EXT" ]];then
                sed -i "/erofs/d" $file
            fi
        done
        blue "AVB 验证禁用完成" "AVB verification disabled successfully"
    fi
}

spoof_bootimg() {
    bootimg=$1
    mkdir -p ${work_dir}/tmp/boot_official
    cp $bootimg ${work_dir}/tmp/boot_official/boot.img
    pushd ${work_dir}/tmp/boot_official
    magiskboot unpack -h ${work_dir}/tmp/boot_official/boot.img > /dev/null 2>&1
    sed -i '/^cmdline=/ s/$/ androidboot.vbmeta.device_state=unlocked/' header
    magiskboot repack ${work_dir}/tmp/boot_official/boot.img  ${work_dir}/tmp/boot_official/new-boot.img
    popd
    cp ${work_dir}/tmp/boot_official/new-boot.img $bootimg
}

patch_kernel_to_bootimg() {
    kernel_file=$1
    dtb_file=$2
    bootimg_name=$3
    mkdir -p ${work_dir}/tmp/boot
    cd ${work_dir}/tmp/boot
    bootimg=$(find ${work_dir}/build/baserom/ -name boot.img)
    cp $bootimg ${work_dir}/tmp/boot/boot.img
    magiskboot unpack -h ${work_dir}/tmp/boot/boot.img > /dev/null 2>&1
    if [ -f ramdisk.cpio ]; then
    comp=$(magiskboot decompress ramdisk.cpio | grep -v 'raw' | sed -n 's;.*\[\(.*\)\];\1;p')
    if [ "$comp" ]; then
        mv -f ramdisk.cpio ramdisk.cpio.$comp
        magiskboot decompress ramdisk.cpio.$comp ramdisk.cpio > /dev/null 2>&1
        if [ $? != 0 ] && $comp --help; then
        $comp -dc ramdisk.cpio.$comp >ramdisk.cpio
        fi
    fi
    mkdir -p ramdisk
    chmod 755 ramdisk
    cd ramdisk
    EXTRACT_UNSAFE_SYMLINKS=1 cpio -d -F ../ramdisk.cpio -i
    disable_avb_verify ${work_dir}/tmp/boot/
    fi
    cp -f $kernel_file ${work_dir}/tmp/boot/kernel
    cp -f $dtb_file ${work_dir}/tmp/boot/dtb
    cd ${work_dir}/tmp/boot/ramdisk/
    find | sed 1d | cpio -H newc -R 0:0 -o -F ../ramdisk_new.cpio > /dev/null 2>&1
    cd ..
    if [ "$comp" ]; then
      magiskboot compress=$comp ramdisk_new.cpio
      if [ $? != 0 ] && $comp --help > /dev/null 2>&1; then
          $comp -9c ramdisk_new.cpio >ramdisk.cpio.$comp
      fi
    fi
    ramdisk=$(ls ramdisk_new.cpio* | tail -n1)
    if [ "$ramdisk" ]; then
      cp -f $ramdisk ramdisk.cpio
      case $comp in
      cpio) nocompflag="-n" ;;
      esac
      magiskboot repack $nocompflag ${work_dir}/tmp/boot/boot.img ${work_dir}/devices/$base_product_device/${bootimg_name} 
    fi
    rm -rf ${work_dir}/tmp/boot
    cd $work_dir
}

patch_kernel() {
    kernel_file=$1
    dtb_file=$2
    bootimg_name=$3
    echo ">> 开始执行 patch_kernel() ..."
    local tmp_dir="${work_dir}/tmp/patch"
    mkdir -p "${tmp_dir}" || { error "无法创建临时目录 ${tmp_dir}"; exit 1; }
    cd "${tmp_dir}" || { error "无法进入 ${tmp_dir}"; exit 1; }

    blue "查找 boot.img" "在 ${work_dir}/build/baserom/ 中查找"
    local bootimg
    bootimg=$(find "${work_dir}/build/baserom/" -name boot.img | head -n 1)
    if [[ -z "$bootimg" ]]; then
        error "未找到 boot.img"
        exit 1
    fi
    cp "$bootimg" boot.img

    blue "解包 boot.img" "调用 magiskboot unpack"
    magiskboot unpack -h boot.img > /dev/null 2>&1
    if [ $? -ne 0 ]; then
        error "解包 boot.img 失败"
        exit 1
    fi

    if [ -f ramdisk.cpio ]; then
        local comp
        comp=$(magiskboot decompress ramdisk.cpio | grep -v 'raw' | sed -n 's;.*\[\(.*\)\];\1;p')
        if [ -n "$comp" ]; then
            mv -f ramdisk.cpio ramdisk.cpio."$comp"
            magiskboot decompress ramdisk.cpio."$comp" ramdisk.cpio > /dev/null 2>&1
            if [ $? -ne 0 ] && $comp --help > /dev/null 2>&1; then
                $comp -dc ramdisk.cpio."$comp" > ramdisk.cpio
            fi
        fi
        mkdir -p ramdisk
        chmod 755 ramdisk
        cd ramdisk || { error "无法进入 ramdisk 目录"; exit 1; }
        EXTRACT_UNSAFE_SYMLINKS=1 cpio -d -F ../ramdisk.cpio -i > /dev/null 2>&1
        cd ..
    fi

    disable_avb_verify "${tmp_dir}/"

    blue "替换 kernel" "复制新内核文件到临时目录"
    cp -f "$kernel_file" "${tmp_dir}/kernel"

    if [[ -f dtb ]] && [[ -n $dtb_file ]]; then
        blue "检测到 dtb 文件" "替换 boot.img 中的 dtb 文件"
        cp -fv "$dtb_file" "${tmp_dir}/dtb"
    fi

    if [ -d ramdisk ]; then
        for f in fstab.qcom fstab.default fstab.emmc; do
            if [ -f "ramdisk/${f}" ]; then
                yellow "检测到" "${tmp_dir}/ramdisk/${f} 存在，无需额外处理"
                if [[ $convert_to_aonly == true ]];then
                    yellow "修改${f}转为A-only"
                    sed -i "/,slotselect/d" ramdisk/${f}
                fi
            fi
        done
    fi

    if [ -d ramdisk ]; then
        cd ramdisk || { error "无法进入 ramdisk 目录"; exit 1; }
        find . | sed 1d | cpio -H newc -R 0:0 -o -F ../ramdisk_new.cpio > /dev/null 2>&1
        cd ..
        if [ -n "$comp" ]; then
            magiskboot compress=$comp ramdisk_new.cpio
            if [ $? -ne 0 ] && $comp --help > /dev/null 2>&1; then
                $comp -9c ramdisk_new.cpio > ramdisk.cpio."$comp"
            fi
        fi
        local ramdisk_file
        ramdisk_file=$(ls ramdisk_new.cpio* | tail -n1)
        [ -n "$ramdisk_file" ] && cp -f "$ramdisk_file" ramdisk.cpio
    fi

    local nocompflag=""
    case $comp in
        cpio) nocompflag="-n" ;;
    esac

    blue "重打包 boot.img" "生成新 boot 镜像"
    magiskboot repack $nocompflag boot.img "${work_dir}/devices/${base_product_device}/${bootimg_name}"
    if [ $? -ne 0 ]; then
        error "重打包 boot.img 失败"
        exit 1
    fi

    local vendor_boot
    vendor_boot=$(find "${work_dir}/build/baserom/" -name vendor_boot.img | head -n 1)
    if [ -n "$vendor_boot" ]; then
        blue "检测到 vendor_boot.img 开始处理 vendor_boot 镜像" "vendor_boot detected, patching..."
        vendor_boot_tmp=$tmp_dir/vendor_boot_tmp
        mkdir -p $vendor_boot_tmp || { error "无法创建 vendor_tmp 目录"; exit 1; }
        cp "$vendor_boot" $vendor_boot_tmp/vendor_boot.img
        cd $vendor_boot_tmp
        magiskboot unpack -h vendor_boot.img > /dev/null 2>&1
        if [ $? -ne 0 ]; then
            error "解包 vendor_boot.img 失败"
            exit 1
        fi

        if [ -f ramdisk.cpio ]; then
            local vcomp
            vcomp=$(magiskboot decompress ramdisk.cpio | grep -v 'raw' | sed -n 's;.*\[\(.*\)\];\1;p')
            if [ -n "$vcomp" ]; then
                mv -f ramdisk.cpio ramdisk.cpio."$vcomp"
                magiskboot decompress ramdisk.cpio."$vcomp" ramdisk.cpio > /dev/null 2>&1
                if [ $? -ne 0 ] && $vcomp --help > /dev/null 2>&1; then
                    $vcomp -dc ramdisk.cpio."$vcomp" > ramdisk.cpio
                fi
            fi
            mkdir -p ramdisk
            chmod 755 ramdisk
            cd ramdisk || { error "无法进入 vendor ramdisk 目录"; exit 1; }
            EXTRACT_UNSAFE_SYMLINKS=1 cpio -d -F ../ramdisk.cpio -i > /dev/null 2>&1
            cd ..
        fi

        if [ -f dtb ]; then
            blue "替换 dtb 文件" "Replacing dtb"
            cp -fv "$dtb_file" "${vendor_boot_tmp}/dtb"
        fi

        if [ -d ramdisk ]; then
            for f in fstab.qcom fstab.default fstab.emmc; do
                if [ -f "ramdisk/${f}" ]; then
                    yellow "检测到" "${vendor_boot_tmp}/ramdisk/${f} 存在，无需额外处理"
                fi
            done
        fi

        if [ -d ramdisk ]; then
            cd ramdisk || { error "无法进入 vendor ramdisk 目录"; exit 1; }
            find . | sed 1d | cpio -H newc -R 0:0 -o -F ../ramdisk_new.cpio > /dev/null 2>&1
            cd ..
            if [ -n "$vcomp" ]; then
                magiskboot compress=$vcomp ramdisk_new.cpio
                if [ $? -ne 0 ] && $vcomp --help > /dev/null 2>&1; then
                    $vcomp -9c ramdisk_new.cpio > ramdisk.cpio."$vcomp"
                fi
            fi
            local vramdisk
            vramdisk=$(ls ramdisk_new.cpio* | tail -n1)
            [ -n "$vramdisk" ] && cp -f "$vramdisk" ramdisk.cpio
        fi

        local v_nocompflag=""
        case $vcomp in
            cpio) v_nocompflag="-n" ;;
        esac
        blue "重打包 vendor_boot.img" "Repacking vendor_boot.img"
        magiskboot repack $v_nocompflag vendor_boot.img "${work_dir}/devices/${base_product_device}/vendor_boot.img"
        if [ $? -ne 0 ]; then
            error "重打包 vendor_boot.img 失败"
            exit 1
        fi
    else
        blue "未检测到 vendor_boot.img 仅处理 boot.img"
    fi

    cd "${work_dir}" || exit 1
    blue "patch_kernel() 处理完成" "patching done"
}

add_feature() {
    feature=$1
    file=$2
    parent_node=$(xmlstarlet sel -t -m "/*" -v "name()" "$file")
    feature_node=$(xmlstarlet sel -t -m "/*/*" -v "name()" -n "$file" | head -n 1)
    found=0
    for xml in $(find build/portrom/images/my_product/etc/ -type f -name "*.xml");do
        if grep -nq "$feature" $xml ; then
            blue "功能${feature}已存在，跳过" "Feature $feature already exists, skipping..."
            found=1
        fi
    done
    if [[ $found == 0 ]] ; then
        blue "添加功能: $feature" "Adding feature $feature"
        sed -i "/<\/$parent_node>/i\\\t\\<$feature_node name=\"$feature\"\/>" "$file"
    fi
}

add_feature_v2() {
    type=$1
    shift

    case "$type" in
        oplus_feature)
            dir="build/portrom/images/my_product/etc/extension"
            base_file="com.oplus.oplus-feature"
            root_tag="oplus-config"
            node_tag="oplus-feature"
            attr_prefix='name='
            ;;
        app_feature)
            dir="build/portrom/images/my_product/etc/extension"
            base_file="com.oplus.app-features"
            root_tag="extend_features"
            node_tag="app_feature"
            attr_prefix='name='
            ;;
        permission_feature)
            dir="build/portrom/images/my_product/etc/permissions"
            base_file="com.oplus.android-features"
            root_tag="permissions"
            node_tag="feature"
            attr_prefix='name='
            ;;
        permission_oplus_feature)
            dir="build/portrom/images/my_product/etc/permissions"
            base_file="oplus.feature-android"
            root_tag="oplus-config"
            node_tag="oplus-feature"
            attr_prefix='name='
            ;;
        *)
            echo "❌ 无效的类型: $type"
            return 1
            ;;
    esac

    output_file="$dir/${base_file}-ext-splus.xml"
    mkdir -p "$dir"

    if [[ ! -f "$output_file" ]]; then
        echo "创建新文件: $output_file"
        cat > "$output_file" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<$root_tag>
</$root_tag>
EOF
    fi

    for entry in "$@"; do
        IFS='^' read -r feature comment extra <<< "$entry"
        [[ "$feature" == "$comment" ]] && comment=""
        [[ -z "$extra" ]] && extra=""

        found=0
        for xml in $(find build/portrom/images/my_product/etc/ -type f -name "*.xml"); do
            if grep -n "$feature" "$xml" | grep -vq "<!--"; then
                blue "功能${feature}已存在，跳过" "Feature $feature already exists, skipping..."
                found=1
                break
            fi
        done

        if [[ $found == 0 ]]; then
            blue "✅ 添加 feature: $feature" "✅ feature: $feature Added."
            attrs="name=\"$feature\""
            [[ -n "$extra" ]] && attrs="$attrs $extra"

            if [[ -n "$comment" ]]; then
                sed -i "/<\/$root_tag>/i\\\    <!-- $comment -->" "$output_file"
            fi
            sed -i "/<\/$root_tag>/i\\\    <$node_tag $attrs\/>" "$output_file"
        fi
    done
}

remove_feature() {
    feature=$1
    force=$2

    if [[ "$force" == "force" ]]; then
        blue "强制删除模式开启：忽略原机检测，直接删除 $feature"
    else
        for file in $(find build/baserom/images/my_product/etc/ -type f -name "*.xml"); do
            if grep -nq "<!--.*$feature.*-->" "$file"; then
                blue "原机有该feature：$feature，但已被注释，继续删除" "Deleting $feature from $(basename $file) as it is commented out..."
            elif grep -nq "$feature" "$file"; then
                blue "原机有该feature：$feature，跳过删除" "Skip deleting $feature from $(basename $file)..."
                return
            fi
        done 
    fi

    for file in $(find build/portrom/images/my_product/etc/ -type f -name "*.xml"); do
        if grep -nq "$feature" "$file"; then
            sed -i "/$feature/d" "$file"
            blue "已删除 $feature 于 $(basename $file)"
        fi
    done
}

update_prop_from_base() {
    source_build_prop="build/baserom/images/my_product/build.prop"
    target_build_prop="build/portrom/images/my_product/build.prop"

    cp "$target_build_prop" tmp/$(basename $target_build_prop).port

    while IFS= read -r line; do
        if [[ -z "$line" || "$line" =~ ^# || "$line" =~ oplusrom || "$line" =~ date ]]; then
            continue
        fi
        key=$(echo "$line" | cut -d'=' -f1)
        value=$(echo "$line" | cut -d'=' -f2-)

        if grep -q "^$key=" "$target_build_prop"; then
            sed -i "s|^$key=.*|$key=$value|" "$target_build_prop"
        else
            echo "$key=$value" >> "$target_build_prop"
        fi
    done < "$source_build_prop"
}

add_prop(){
    prop=$1
    value=$2
    if ! grep -q "${prop}" build/portrom/images/my_product/build.prop;then
        blue "添加prop: $prop=$value" "Adding prop: $prop=$value"
        echo "$prop=$value" >> build/portrom/images/my_product/build.prop
    elif grep -q "${prop}" build/portrom/images/my_product/build.prop;then
        blue "修改prop: $prop=$value" "Editing prop: $prop=$value"
        sed -i "s/${prop}=.*/${prop}=${value}/g" build/portrom/images/my_product/build.prop
    fi
}

remove_prop(){
    prop=$1
    if ! grep -q "${prop}" build/baserom/images/my_product/build.prop;then
        blue "删除prop: $prop" "Remove prop: $prop"
        sed -i "/${prop}/d" build/portrom/images/my_product/build.prop
    fi
}

add_prop_v2(){
    prop=$1
    value=$2
    splus_prop="build/portrom/images/my_product/etc/splus/build.prop"
    portrom_prop="build/portrom/images/my_product/build.prop"

    if ! grep -q "^${prop}=" "$splus_prop" && ! grep -q "^${prop}=" "$portrom_prop"; then
        blue "添加prop: $prop=$value" "Adding prop: $prop=$value"
        echo "$prop=$value" >> "$splus_prop"
        return
    fi

    if grep -q "^${prop}=" "$splus_prop"; then
        blue "修改prop（splus）: $prop=$value" "Editing prop (splus): $prop=$value"
        sed -i "s|^${prop}=.*|${prop}=${value}|" "$splus_prop"
    fi

    if grep -q "^${prop}=" "$portrom_prop"; then
        blue "修改prop（portrom）: $prop=$value" "Editing prop (portrom): $prop=$value"
        sed -i "s|^${prop}=.*|${prop}=${value}|" "$portrom_prop"
    fi
}

remove_prop_v2() {
    prop="${1}"
    force="${2}"
    escaped_prop=$(echo "${prop}" | sed 's/\./\\./g')
    
    if [[ -n ${force} ]]; then
        blue "Force remove prop: ${prop}"
        sed -i -E "/^(${escaped_prop}=|${escaped_prop}\.)/s/^/#/" build/portrom/images/my_product/etc/splus/build.prop
        sed -i -E "/^(${escaped_prop}=|${escaped_prop}\.)/s/^/#/" build/portrom/images/my_product/build.prop
    else
        if ! grep -q -E "^(${escaped_prop}=|${escaped_prop}\.)" build/baserom/images/my_product/build.prop; then
            blue "Remove prop: ${prop}"
            sed -i -E "/^(${escaped_prop}=|${escaped_prop}\.)/s/^/#/" build/portrom/images/my_product/etc/splus/build.prop
            sed -i -E "/^(${escaped_prop}=|${escaped_prop}\.)/s/^/#/" build/portrom/images/my_product/build.prop
        else
            blue "Keep prop (exists in base): ${prop}"
        fi
    fi
}

prepare_base_prop() {
    source_build_prop="build/baserom/images/my_product/build.prop"
    target_build_prop="build/portrom/images/my_product/build.prop"
    splus_prop="build/portrom/images/my_product/etc/splus/build.prop"

    mkdir -p "$(dirname "$target_build_prop")"
    mkdir -p "$(dirname "$splus_prop")"

    [[ ! -d tmp ]] && mkdir tmp

    cp -f "$target_build_prop" tmp/build.prop.portrom.bak
    cp -f "$source_build_prop" "$target_build_prop"

    echo "# 移植包新增的属性" > "$splus_prop"

    if ! grep -q "^import /mnt/vendor/my_product/etc/splus/build.prop" "$target_build_prop"; then
        echo "" >> "$target_build_prop"
        echo "import /mnt/vendor/my_product/etc/splus/build.prop" >> "$target_build_prop"
    fi
}

add_prop_from_port() {
    base_build_prop="build/baserom/images/my_product/build.prop"
    old_portrom_prop="tmp/build.prop.portrom.bak"
    splus_prop="build/portrom/images/my_product/etc/splus/build.prop"
    
    force_keys=(
        ro.build.version.oplusrom
        ro.build.version.oplusrom.display
        ro.build.version.oplusrom.confidential
        ro.build.version.realmeui
    )

    declare -A base_props
    while IFS='=' read -r key value; do
        [[ -z "$key" || "$key" =~ ^# ]] && continue
        base_props["$key"]="$value"
    done < "$base_build_prop"

    temp_file=$(mktemp)
    
    while IFS='=' read -r key value; do
        [[ -z "$key" || "$key" =~ ^# ]] && continue
        if [[ " ${force_keys[*]} " == *" $key "* ]]; then
            continue
        fi
        if [[ ! -v base_props["$key"] ]]; then
            echo "$key=$value" >> "$temp_file"
            blue "新增: $key=$value" "Added: $key=$value"
        fi
    done < "$old_portrom_prop"

    for key in "${force_keys[@]}"; do
        value=$(grep -m1 "^${key}=" "$old_portrom_prop" | awk -F'=' '{print $2}' | tr -d '\n\r')
        if [[ -n "$value" ]]; then
            sed -i "/^${key}=/d" "$temp_file" 2>/dev/null
            echo "$key=$value" >> "$temp_file"
            blue "强制更新属性: $key=$value" "Force update: $key=$value"
        fi
    done

    cat "$temp_file" >> "$splus_prop"
    rm -f "$temp_file"
}

smali_wrapper() {
    source_dr=$(realpath $1)
    source_apk=$(realpath $2)
    if [[ $is_eu_rom == "true" ]]; then
       SMALI_COMMAND="java -jar bin/apktool/smali-3.0.5.jar"
       BAKSMALI_COMMAND="java -jar bin/apktool/baksmali-3.0.5.jar" 
    else
       SMALI_COMMAND="java -jar bin/apktool/smali.jar"
       BAKSMALI_COMMAND="java -jar bin/apktool/baksmali.jar"
    fi

    for classes_folder in $(find $source_dr -maxdepth 1 -type d -name "classes*");do
        classes=$(basename $classes_folder)
        ${SMALI_COMMAND} a --api ${port_android_sdk} $source_dr/${classes} -o $source_dr/${classes}.dex || error " Smaling 失败" "Smaling failed"
    done

    pushd $source_dr >/dev/null || exit
    for classes_dex in $(find . -type f -name "*.dex"); do
        7z a -y -mx0 -tzip $(realpath $source_apk) $classes_dex >/dev/null || error "修改$source_apk" "Failed to modify $source_apk"
    done
    popd >/dev/null || exit
    
    yellow "修补$source_apk 完成" "Fix $source_apk completed"
}

baksmali_wrapper() {
    if [[ $is_eu_rom == "true" ]]; then
       SMALI_COMMAND="java -jar bin/apktool/smali-3.0.5.jar"
       BAKSMALI_COMMAND="java -jar bin/apktool/baksmali-3.0.5.jar" 
    else
       SMALI_COMMAND="java -jar bin/apktool/smali.jar"
       BAKSMALI_COMMAND="java -jar bin/apktool/baksmali.jar"
    fi
    targetfilefullpath=$1
    if [ -f $targetfilefullpath ];then
        targetfilename=$(basename $targetfilefullpath)
        yellow "正在修改 $targetfilename" "Modifying $targetfilename"
        foldername=${targetfilename%.*}
        rm -rf tmp/$foldername/
        mkdir -p tmp/$foldername/
        cp -rf $targetfilefullpath tmp/$foldername/
        cp tmp/$foldername/$foldername.apk tmp/$foldername/${foldername}_org.apk
        7z x -y tmp/$foldername/$targetfilename *.dex -otmp/$foldername >/dev/null
        for dexfile in tmp/$foldername/*.dex;do
            smalifname=${dexfile%.*}
            smalifname=$(echo $smalifname | cut -d "/" -f 3)
            ${BAKSMALI_COMMAND} d --api ${port_android_sdk} ${dexfile} -o tmp/$foldername/$smalifname 2>&1 || error " Baksmaling 失败" "Baksmaling failed"
        done
    fi
}

patch_smartsidecar() {
    blue "Patching SmartSidecar APK"
    SmartSideBarAPK=$(find build/portrom/images/ -type f -name "SmartSideBar.apk" )
    baksmali_wrapper $SmartSideBarAPK
    RealmeUtilsSmali=$(find tmp/SmartSideBar -type f -name "RealmeUtils.smali")
    python3 bin/patchmethod.py $RealmeUtilsSmali "isRealmeBrand"
    smali_wrapper tmp/SmartSideBar tmp/SmartSideBar/SmartSideBar.apk
    zipalign -p -f -v 4 tmp/SmartSideBar/SmartSideBar.apk $SmartSideBarAPK > /dev/null 2>&1
    apksigner sign -v --key otatools/key/testkey.pk8 --cert otatools/key/testkey.x509.pem $SmartSideBarAPK
    apksigner verify -v $SmartSideBarAPK
}

convert_version_to_number() {
    local version="$1"
    IFS='.' read -ra parts <<< "$version"
    local major=${parts[0]:-0}
    local minor=${parts[1]:-0}
    local patch=${parts[2]:-0}
    echo $((major * 10000 + minor * 100 + patch))
}

ver_gte() {
    local current_num target_num
    current_num=$(convert_version_to_number "$1")
    target_num=$(convert_version_to_number "$2")
    [[ $current_num -ge $target_num ]]
}

get_oplusrom_version() {
    local max_version=""
    local max_version_number=0
    local prop_files=(
        "build/portrom/images/my_manifest/build.prop"
        "build/portrom/images/my_product/build.prop"
    )
    
    for prop_file in "${prop_files[@]}"; do
        if [[ -f "$prop_file" ]]; then
            local version_value=$(grep -E "^ro\.build\.version\.oplusrom\.display=" "$prop_file" 2>/dev/null | cut -d'=' -f2)
            if [[ -n "$version_value" ]]; then
                local clean_version=$(echo "$version_value" | sed 's/[^0-9.]//g')
                IFS='.' read -ra parts <<< "$clean_version"
                local version_number=$((${parts[0]:-0} * 10000 + ${parts[1]:-0} * 100 + ${parts[2]:-0}))
                if [[ $version_number -gt $max_version_number ]]; then
                    max_version_number=$version_number
                    max_version="$clean_version"
                fi
            fi
        fi
    done
    
    echo "$max_version"
}

trap 'error "Script interrupted! Exiting to prevent accidental deletion." ; exit 1' SIGINT

add_module() {
    source $1
    if [[ $port_android_version -ge $module_required_android_version ]]; then
        continue
    fi
    if [[ $module_requires_experimental -eq $experimental ]]; then
        continue
    fi
    blue "模块: ${module_display_name_cn}" "Module: ${module_display_name}"
    mkdir -p cache/${module_name}
    curl -L ${module_repo}/raw/refs/heads/${module_repo_branch}/${module_name}/files.zip -o cache/${module_name}/files.zip
    curl -L ${module_repo}/raw/refs/heads/${module_repo_branch}/${module_name}/script.sh -o cache/${module_name}/script.sh
    module_files=cache/${module_name}/files
    unzip -o cache/${module_name}/files.zip -d ${module_files}
    source cache/${module_name}/script.sh
}

resolveDownloadCheck() {
    link=$1
    curl -Lsv -I --compressed -H "userId: oplus-ota|16002018" -H "User-Agent: okhttp/3.12.12" -H "Accept: */*" -H "Connection: Keep-Alive" "${link}" 2>&1 | grep -i "< location:" | awk '{print $3}' | tr -d '\r'
}

fetchOTA() {
    python tomboy_lite.py --anti 1 --mode taste $1 $2 | grep downloadCheck
}

# =========================================================
# Android 17 Compatibility Helpers (for A16+ Base ROMs)
# =========================================================

ensure_android_ext_shared_library() {
    local image_root="build/portrom/images"
    local target="${image_root}/my_bigball/non_overlay/app/GoogleExtShared/GoogleExtShared.apk"
    local source="" candidate
    [[ -d "${image_root}/my_bigball" ]] || return 0
    if [[ ! -f "${target}" ]]; then
        for candidate in \
            "${image_root}/my_product/non_overlay/app/GoogleExtShared/GoogleExtShared.apk" \
            "build/baserom/images/my_product/non_overlay/app/GoogleExtShared/GoogleExtShared.apk"; do
            if [[ -f "${candidate}" ]]; then
                source="${candidate}"
                break
            fi
        done
        [[ -n "${source}" ]] || return 0
        mkdir -p "$(dirname "${target}")" || return 1
        mv -f -- "${source}" "${target}" || return 1
    fi

    local contexts="${image_root}/config/my_bigball_file_contexts"
    local fs_config="${image_root}/config/my_bigball_fs_config"
    if [[ -f "${contexts}" ]] && ! grep -qF '/my_bigball/non_overlay/app/GoogleExtShared' "${contexts}"; then
        printf '%s\tu:object_r:system_file:s0\n' \
            '/my_bigball/non_overlay/app/GoogleExtShared(/.*)?' >> "${contexts}"
    fi
    if [[ -f "${fs_config}" ]] && ! grep -qF 'my_bigball/non_overlay/app/GoogleExtShared' "${fs_config}"; then
        printf '%s\t0 0 755\n' 'my_bigball/non_overlay/app/GoogleExtShared' >> "${fs_config}"
    fi
}

a17_patch_vendor_context_file() {
    local contexts_file="$1"
    local temp_file="${contexts_file}.a17.$$"
    [[ -f "${contexts_file}" ]] || return 0

    awk '
        BEGIN {
            count = split("FrameworksResTarget_Vendor SecureElementResTarget_Vendor WifiResMainlineTarget WifiResMainlineTarget_spf WifiResTarget WifiResTarget_spf", names, " ");
        }
        {
            for (i = 1; i <= count; ++i) {
                if (index($0, "/vendor/overlay/" names[i]) == 1)
                    sub(/u:object_r:vendor_file:s0[[:space:]]*$/, "u:object_r:vendor_overlay_file:s0");
            }
            print;
        }
    ' "${contexts_file}" > "${temp_file}" || { rm -f -- "${temp_file}"; return 1; }
    mv -f -- "${temp_file}" "${contexts_file}" || return 1

    if ! grep -Fq '/vendor/overlay(/.*)?' "${contexts_file}"; then
        printf '/vendor/overlay(/.*)? u:object_r:vendor_overlay_file:s0\n' >> "${contexts_file}" || return 1
    fi
    if ! grep -Eq '^/dev/ion[[:space:]]' "${contexts_file}"; then
        printf '/dev/ion u:object_r:ion_device:s0\n' >> "${contexts_file}" || return 1
    fi
}

a17_stage_compat() {
    [[ "${port_android_version:-}" == "17" ]] || return 0
    blue "Applying Android 17 compatibility fixes..."

    local images_root="build/portrom/images"

    # 1. Patch vendor SELinux file_contexts (build config + runtime copy)
    a17_patch_vendor_context_file "${images_root}/config/vendor_file_contexts" || return 1
    a17_patch_vendor_context_file "${images_root}/vendor/etc/selinux/vendor_file_contexts" || return 1
    green "A17 vendor_file_contexts patched."

    # 2. Allow renameat2 in qspm seccomp policy
    local qspm_policy="${images_root}/vendor/etc/seccomp_policy/qspm.policy"
    if [[ -f "${qspm_policy}" ]]; then
        if ! grep -qxF 'renameat2: 1' "${qspm_policy}"; then
            if grep -qxF 'renameat: 1' "${qspm_policy}"; then
                sed -i '/^renameat: 1$/a renameat2: 1' "${qspm_policy}"
            else
                printf '\nrenameat2: 1\n' >> "${qspm_policy}"
            fi
        fi
        green "A17 qspm.policy patched (renameat2 allowed)."
    fi

    # 3. Disable NFC debug/smartcard recording defaults
    local my_prod_prop="${images_root}/my_product/build.prop"
    if [[ -f "${my_prod_prop}" ]]; then
        sed -i '/^persist\.nfc\.smartcard\.recorder\.enable=/d' "${my_prod_prop}"
        sed -i '/^persist\.nfc\.vendor_debug_enabled=/d' "${my_prod_prop}"
        sed -i '/^persist\.nfc\.snoop_log_mode=/d' "${my_prod_prop}"
        {
            echo "persist.nfc.smartcard.recorder.enable=false"
            echo "persist.nfc.vendor_debug_enabled=false"
            echo "persist.nfc.snoop_log_mode=filtered"
        } >> "${my_prod_prop}"
        green "A17 NFC default properties applied."
    fi

    # 4. Patch OplusWifiResource.apk (fixes A17 WifiService radioStats NPE bootloop)
    local wifi_rro="${images_root}/system_ext/overlay/OplusWifiResource.apk"
    local framework_res="${images_root}/system/system/framework/framework-res.apk"
    local oplus_framework_res="${images_root}/system_ext/framework/oplus-framework-res.apk"
    local apkeditor_jar="bin/apktool/APKEditor.jar"
    local apksigner="otatools/bin/apksigner"
    local signing_key="otatools/key/testkey.pk8"
    local signing_cert="otatools/key/testkey.x509.pem"

    if [[ -f "${wifi_rro}" && -f "${framework_res}" && -f "${oplus_framework_res}" ]]; then
        local a17_tmp decoded_dir unsigned_apk signed_apk bool_file
        a17_tmp="$(mktemp -d "${TMPDIR:-tmp}/a17-wifi.XXXXXX")"
        decoded_dir="${a17_tmp}/OplusWifiResource"
        unsigned_apk="${a17_tmp}/OplusWifiResource-unsigned.apk"
        signed_apk="${a17_tmp}/OplusWifiResource-signed.apk"

        blue "Patching OplusWifiResource.apk for Android 17..."
        java -jar "${apkeditor_jar}" d -f -t xml \
            -i "${wifi_rro}" -o "${decoded_dir}" \
            -framework "${framework_res}" -framework "${oplus_framework_res}" || {
            error "APKEditor failed to decode OplusWifiResource.apk"
            rm -rf -- "${a17_tmp}"
            return 1
        }

        bool_file="$(grep -R -l --include='bools.xml' 'config_wifiChannelUtilizationOverrideEnabled' "${decoded_dir}" 2>/dev/null | head -n 1)"
        if [[ -n "${bool_file}" ]]; then
            sed -E -i 's#(<bool[[:space:]]+name="config_wifiChannelUtilizationOverrideEnabled">)[^<]*(</bool>)#\1true\2#' "${bool_file}"
            java -jar "${apkeditor_jar}" b -f \
                -i "${decoded_dir}" -o "${unsigned_apk}" \
                -framework "${framework_res}" -framework "${oplus_framework_res}" || {
                error "APKEditor failed to rebuild OplusWifiResource.apk"
                rm -rf -- "${a17_tmp}"
                return 1
            }
            "${apksigner}" sign --in "${unsigned_apk}" --out "${signed_apk}" \
                --key "${signing_key}" --cert "${signing_cert}" \
                --v1-signing-enabled true --v2-signing-enabled true --v3-signing-enabled true || {
                error "Failed to sign OplusWifiResource.apk"
                rm -rf -- "${a17_tmp}"
                return 1
            }
            chmod --reference="${wifi_rro}" "${signed_apk}" 2>/dev/null || true
            cp -p -- "${signed_apk}" "${wifi_rro}"
            green "OplusWifiResource.apk patched and signed."
        else
            yellow "config_wifiChannelUtilizationOverrideEnabled not found in OplusWifiResource.apk; skipping."
        fi
        rm -rf -- "${a17_tmp}"
    fi
}
