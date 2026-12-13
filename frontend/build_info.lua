-- Build metadata embedded in each Papa_KoReader APK.
-- The Android APK workflow replaces the revision and run-number placeholders
-- before packaging, so this information is available offline in Help > About.

local BuildInfo = {
    label = "Papa_KoReader | @REVISION@ | Build #@BUILD_NUMBER@",
    notes = {
        "• เพิ่มชุดคำศัพท์สำหรับการตัดคำภาษาไทย โดยเน้นข้อความนิยายไทย",
        "• บรรจุฟอนต์ Sarabun และฟอนต์ไทยเพิ่มเติมไว้ใน APK สำหรับส่วนติดต่อและการปรับรูปแบบ EPUB",
        "• เพิ่มชื่อฟอนต์ FCParagraph, FCParagraph Ext และ FCParagraph Cond เพื่อเรียกใช้จาก EPUB User Style Tweaks",
        "• ฟอนต์ FCParagraph จะไม่ถูกบังคับใช้กับ EPUB โดยอัตโนมัติ และไม่เขียนทับ CSS เริ่มต้นของหนังสือ",
        "• การเลือกน้ำหนักและรูปแบบตัวเอียง/ตัวหนาขึ้นอยู่กับ CSS, markup ของ EPUB และไฟล์ฟอนต์ที่มีอยู่จริง",
        "• เพิ่ม CSS Style Editor สำหรับสร้างไฟล์ User Style Tweaks ใหม่และแก้ไขไฟล์ CSS ที่มีอยู่ภายในแอป",
        "• ปรับการจัดการตัวอักษรใน Blockquotes และข้อความในวงเล็บ ให้ใช้รูปแบบตัวอักษรของ container โดยคง italic เฉพาะข้อความที่กำกับด้วย em/i",
    },
}

return BuildInfo
