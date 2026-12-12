//! Fixed identities (docs/02 §1). NEVER change after the first public release.
//!
//! Kanmli: every GUID here is Kanmli's own, so Kanmli never collides with an installed Type3arabi
//! (upstream's identities are listed in docs/02 §1 of upstream's documentation).

/// TIP CLSID {D0B0765D-B266-4F5C-BB23-2001E49483F7}
pub const CLSID_TIP: u128 = 0xD0B0765D_B266_4F5C_BB23_2001E49483F7;
/// Profile GUID {CDCE6BAA-CBE0-48A1-8E87-D977552F1E39}
pub const GUID_PROFILE: u128 = 0xCDCE6BAA_CBE0_48A1_8E87_D977552F1E39;
/// Display attribute: composing preview {A7A67710-629F-4DA4-93AA-BDEE4B172898}
pub const GUID_DISPLAY_ATTR_INPUT: u128 = 0xA7A67710_629F_4DA4_93AA_BDEE4B172898;
/// Display attribute: tashkeel editing {34C039D4-C731-45FD-9764-356253AEF414}
pub const GUID_DISPLAY_ATTR_TASHKEEL: u128 = 0x34C039D4_C731_45FD_9764_356253AEF414;
/// Private compartment: engine mode {79CEC18B-0743-47F1-B4DB-A3DA6A8F348E}
pub const GUID_COMPARTMENT_MODE: u128 = 0x79CEC18B_0743_47F1_B4DB_A3DA6A8F348E;
/// Preserved key: Arabic/Latin toggle {8CEAAA9E-AD4C-4B1E-9319-1CC04E3946E8}
pub const GUID_PRESERVED_TOGGLE: u128 = 0x8CEAAA9E_AD4C_4B1E_9319_1CC04E3946E8;
/// MSI UpgradeCode {CF8AFAA8-5C08-4748-B985-336CADC803A3} (kept here for one source of truth)
pub const MSI_UPGRADE_CODE: u128 = 0xCF8AFAA8_5C08_4748_B985_336CADC803A3;
/// Reserved (reconversion function provider) {423D2C72-3567-459F-A456-4780B7D63508}
pub const GUID_RESERVED_RECONVERSION: u128 = 0x423D2C72_3567_459F_A456_4780B7D63508;

/// Profile description shown by Windows.
pub const PROFILE_DESCRIPTION: &str = "Kanmli";

/// The single LANGID the profile is registered under (docs/02 §2.1, Owner decision O10):
/// ar-SA. Users see exactly one entry, "Arabic (Saudi Arabia) · Kanmli"; dialects are an engine
/// concern, never a user-visible keyboard choice.
pub const LANGID: u16 = 0x0401;

/// Every Arabic LANGID an earlier dev build registered the profile under. Registration no longer
/// uses these; `DllUnregisterServer` removes the profile from all of them so old installs are cleaned.
pub const LEGACY_LANGIDS: [u16; 16] = [
    0x0401, 0x0801, 0x0C01, 0x1001, 0x1401, 0x1801, 0x1C01, 0x2001, 0x2401, 0x2801, 0x2C01, 0x3001,
    0x3401, 0x3801, 0x3C01, 0x4001,
];

/// `dwExtraInfo` tag for keys we re-inject (docs/02 §5.3). Kanmli: "KNML" (upstream's is "T3AR").
pub const REINJECT_MAGIC: usize = 0x4B4E_4D4C;

/// Format a GUID as registry text `{XXXXXXXX-XXXX-XXXX-XXXX-XXXXXXXXXXXX}`.
pub fn guid_string(g: u128) -> String {
    let h = format!("{g:032X}");
    format!(
        "{{{}-{}-{}-{}-{}}}",
        &h[0..8],
        &h[8..12],
        &h[12..16],
        &h[16..20],
        &h[20..32]
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn guid_text_and_kanmli_identity() {
        assert_eq!(
            guid_string(CLSID_TIP),
            "{D0B0765D-B266-4F5C-BB23-2001E49483F7}"
        );
        assert_eq!(
            guid_string(GUID_PROFILE),
            "{CDCE6BAA-CBE0-48A1-8E87-D977552F1E39}"
        );
        let all = [
            CLSID_TIP,
            GUID_PROFILE,
            GUID_DISPLAY_ATTR_INPUT,
            GUID_DISPLAY_ATTR_TASHKEEL,
            GUID_COMPARTMENT_MODE,
            GUID_PRESERVED_TOGGLE,
            MSI_UPGRADE_CODE,
            GUID_RESERVED_RECONVERSION,
        ];
        // Kanmli: none of upstream's identities (docs/02 §1) is reused, and all are distinct.
        let docs = include_str!("../../../docs/02-tsf-integration.md");
        for (i, g) in all.iter().enumerate() {
            assert!(
                !docs.contains(&guid_string(*g)),
                "{} is upstream's",
                guid_string(*g)
            );
            assert!(all[i + 1..].iter().all(|h| h != g));
        }
        assert_eq!(LANGID & 0x3FF, 0x01); // LANG_ARABIC
        assert!(LEGACY_LANGIDS.iter().all(|l| l & 0x3FF == 0x01));
        assert!(LEGACY_LANGIDS.contains(&LANGID));
    }
}
