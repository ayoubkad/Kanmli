//! Kanmli: print every input profile TSF knows for Arabic (Saudi Arabia), as the Win+Space list
//! shows them: `tip|layout <TAB> enabled|disabled <TAB> name`. Used by the Windows CI job to check
//! that the installed keyboard is listed and enabled, and gone after uninstalling.
//!
//!   cargo run -p t3a-hotkey --example tsf_profiles --target x86_64-pc-windows-msvc

#[cfg(not(windows))]
fn main() {}

#[cfg(windows)]
fn main() {
    for p in t3a_hotkey::profile::list_profiles(0x0401) {
        println!(
            "{}\t{}\t{}",
            if p.tip { "tip" } else { "layout" },
            if p.enabled { "enabled" } else { "disabled" },
            p.name
        );
    }
}
