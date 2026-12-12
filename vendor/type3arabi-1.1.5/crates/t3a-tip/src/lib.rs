//! # t3a-tip — the TSF Text Input Processor (docs/02-tsf-integration.md)
//!
//! Portable modules (compiled and tested everywhere): `anchor`, `ids`, `kanmli`, `keyrouter`, `traymenu`.
//! Windows modules (M1): COM class factory, `TextService`, sinks, compositions, edit sessions,
//! display attributes, lang-bar mode item, UIElement, registration, `guard` (panic safety).
//!
//! AGENTS.md R1: every exported function and COM method body goes through `guard()`.

pub mod anchor;
pub mod ids;
pub mod kanmli;
pub mod keyrouter;
pub mod traymenu;

// Kanmli: Kanmli's own code shared with the Mac app (the default word list, writing profiles and the
// helpers they use), compiled here unchanged from the repository's `core/src/`.
#[doc(hidden)]
#[path = "../../../../../core/src/learn.rs"]
pub mod learn;
#[path = "../../../../../core/src/profile.rs"]
pub mod profile;
#[path = "../../../../../core/src/words.rs"]
pub mod words;

#[cfg(windows)]
mod win;

#[cfg(windows)]
#[allow(unused_imports)]
pub use win::*;
