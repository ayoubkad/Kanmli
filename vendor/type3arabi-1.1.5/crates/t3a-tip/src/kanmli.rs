//! Kanmli on Windows: what the keyboard (`win::service`) takes from Kanmli, in portable code that is
//! built and tested on every OS.
//!
//! - Darija by default (`config_from`); the dialect menu's order is `traymenu::DIALECTS`.
//! - The default word list (`default-words.tsv` in the install folder) as the lowest learned layer,
//!   for the dialect being typed (`DefaultWords`).
//! - A writing profile saved by Kanmli, put in the user folder as `user\base.kanmli`, as the base layer
//!   (`load_base`).
//! - Learning as in Kanmli for Mac (`record_commit`): a plain Space, Enter or punctuation on the first
//!   word is a light vote that never puts a word first by itself; another word, the Latin kept with
//!   Esc, or a word edited with the tashkeel editor is a choice, and the first word is turned down.
//!
//! The parsing code is Kanmli's own (`core/src/words.rs`, `profile.rs`, `learn.rs`), compiled into this
//! crate unchanged (see `lib.rs`).

use crate::profile::Profile;
use crate::words::Words;
use std::path::{Path, PathBuf};
use t3a_engine::dialect::{argmax, Dialect, Posterior};
use t3a_engine::user::RAW_LATIN;
use t3a_engine::{Config, Engine, Session, UserStore};

/// The dialect of a fresh install: Darija.
pub const DEFAULT_DIALECT: &str = "MAG";
/// The default word list, next to the model in the install folder.
pub const WORDS_FILE_NAME: &str = "default-words.tsv";
/// A writing profile in the user folder becomes the base (the second name: profiles saved by 0.3).
pub const BASE_FILE_NAMES: [&str; 2] = ["base.kanmli", "base.lyprofile"];

/// True when `text` (config.toml) sets the dialect itself.
fn sets_dialect(text: &str) -> bool {
    let mut table = String::new();
    for line in text.lines().map(str::trim) {
        if line.starts_with('[') {
            table = line.trim_matches(|c| c == '[' || c == ']').trim().to_string();
            continue;
        }
        let Some((key, _)) = line.split_once('=') else {
            continue;
        };
        let key = key.trim();
        if (table == "dialect" && key == "profile") || (table.is_empty() && key == "dialect.profile") {
            return true;
        }
    }
    false
}

/// The keyboard's settings from config.toml (`None`: no file yet). Like upstream's, except that the
/// dialect is Darija unless the file sets another.
pub fn config_from(text: Option<&str>) -> Config {
    let mut c = text.map(|t| Config::parse(t).0).unwrap_or_default();
    if !text.is_some_and(sets_dialect) {
        c.dialect_profile = DEFAULT_DIALECT.into();
    }
    c
}

/// The session the keyboard types into (`win::service` creates its sessions with this).
pub fn session<'e>(engine: &'e Engine, config: &Config) -> Session<'e> {
    Session::new(engine, config.to_engine_settings())
}

/// Record a commit in the user store. `index`: the candidate committed (the Latin kept with Esc is
/// the last one); `explicit`: chosen in the tashkeel editor; `top`: the first candidate, as listed.
/// Returns the journal records sent.
pub fn record_commit(
    store: &UserStore,
    key: &str,
    word: &str,
    index: usize,
    explicit: bool,
    top: Option<&str>,
) -> u64 {
    if index == 0 && !explicit && word != RAW_LATIN {
        store.record_weak(key, word)
    } else {
        store.record_confirm(key, word, top.filter(|t| *t != word))
    }
}

/// The default word list and the dialect its layer was last built for.
#[derive(Default)]
pub struct DefaultWords {
    words: Words,
    built_for: Option<Dialect>,
}

impl DefaultWords {
    /// The first readable file among `candidates`. Rows with problems are left out (the build checks
    /// the list, so there are none in a release).
    pub fn load(candidates: &[PathBuf]) -> Self {
        let text = candidates.iter().find_map(|p| std::fs::read_to_string(p).ok());
        Self::from_text(text.as_deref().unwrap_or(""))
    }

    pub fn from_text(text: &str) -> Self {
        Self {
            words: Words::parse(text).0,
            built_for: None,
        }
    }

    /// (words, names).
    pub fn counts(&self) -> (usize, usize) {
        self.words.counts()
    }

    /// Put the layer for the dialect being typed (`pi`: the session's dialect posterior; in
    /// Automatic, the guess so far) under `store`'s base. Does nothing when that dialect did not
    /// change. Returns whether the layer was rebuilt.
    pub fn apply(&mut self, store: &UserStore, pi: &Posterior) -> bool {
        let d = argmax(pi);
        if self.built_for == Some(d) {
            return false;
        }
        self.built_for = Some(d);
        store.set_defaults((!self.words.is_empty()).then(|| self.words.for_dialect(d)));
        true
    }
}

/// Where the default word list may be, for a keyboard DLL at `dll`: next to it, one folder up (the
/// install folder: `<install>\x64\t3a_tip.dll`), then `install_dir`.
pub fn words_candidates(dll: Option<&Path>, install_dir: &Path) -> Vec<PathBuf> {
    let mut out = Vec::new();
    if let Some(dir) = dll.and_then(Path::parent) {
        out.push(dir.join(WORDS_FILE_NAME));
        if let Some(up) = dir.parent() {
            out.push(up.join(WORDS_FILE_NAME));
        }
    }
    out.push(install_dir.join(WORDS_FILE_NAME));
    out
}

/// Use the writing profile in `user_dir` (if any) as the base of `store`. Returns its entry count.
pub fn load_base(store: &UserStore, user_dir: &Path) -> usize {
    let text = BASE_FILE_NAMES
        .iter()
        .find_map(|n| std::fs::read_to_string(user_dir.join(n)).ok());
    let profile = text
        .and_then(|t| Profile::parse(&t).ok())
        .map(|(p, _)| p)
        .filter(|p| !p.is_empty());
    let n = profile.as_ref().map_or(0, |p| p.counts().entries);
    store.set_base(profile.as_ref().map(Profile::to_memory_user));
    n
}

#[cfg(test)]
mod tests {
    use super::*;
    use t3a_engine::normalize::InputChar;
    use t3a_engine::{NoUser, UserScorer};

    fn root() -> PathBuf {
        Path::new(env!("CARGO_MANIFEST_DIR")).join("../../../..")
    }

    /// The release model, or `None` (the test is skipped with a message) on a checkout without it.
    fn engine() -> Option<&'static Engine> {
        let p = root().join("models/type3arabi.dat");
        let Ok(file) = t3a_data::DataFile::open(&p) else {
            eprintln!("skipped: {} not found (scripts/fetch-model.sh)", p.display());
            return None;
        };
        let file: &'static t3a_data::DataFile = Box::leak(Box::new(file));
        let engine = Engine::new(file.view().ok()?).ok()?;
        Some(Box::leak(Box::new(engine)))
    }

    fn first(s: &mut Session, latin: &str, user: &dyn UserScorer) -> String {
        s.reset();
        for c in latin.chars() {
            s.push(InputChar::new(c), user);
        }
        let top = s.candidates().items.first().map(|c| c.text.clone()).unwrap_or_default();
        s.reset();
        top
    }

    fn tempdir(name: &str) -> PathBuf {
        let d = std::env::temp_dir().join(format!("kanmli-tip-{name}-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&d);
        d
    }

    #[test]
    fn a_fresh_install_types_darija_and_a_config_can_choose_another_dialect() {
        assert_eq!(config_from(None).dialect_profile, "MAG");
        assert_eq!(config_from(Some("[learning]\nenabled = false\n")).dialect_profile, "MAG");
        assert_eq!(config_from(Some("[dialect]\nprofile = \"EGY\"\n")).dialect_profile, "EGY");
        assert_eq!(config_from(Some("[dialect]\nprofile = \"auto\"\n")).dialect_profile, "auto");
        // What the tray menu writes keeps the dialect it shows.
        let mut c = config_from(None);
        c.dialect_profile = "MSA".into();
        assert_eq!(config_from(Some(&c.to_toml())).dialect_profile, "MSA");
        assert_eq!(config_from(Some(&config_from(None).to_toml())).dialect_profile, "MAG");
        assert_eq!(config_from(None).to_engine_settings().fixed_dialect, Some(Dialect::Mag));
    }

    /// The keyboard's first choice equals Kanmli for Mac's (the same engine, through the session the
    /// keyboard creates), for every word of the tuned lists. The expected files come from the Mac
    /// build: `kanmli-eval <list> --dialect <d> --first` (the macOS CI job checks they are current).
    #[test]
    fn first_choices_are_those_of_the_mac_build() {
        let Some(engine) = engine() else { return };
        let mut checked = 0;
        for (list, profile) in [
            ("darija-182", None),
            ("darija-dev-60", None),
            ("standard-arabic-59", Some("[dialect]\nprofile = \"MSA\"\n")),
        ] {
            let suffix = if profile.is_some() { "standard" } else { "darija" };
            let path = root().join(format!("eval/expected/{list}.{suffix}.tsv"));
            let expected = std::fs::read_to_string(&path).unwrap_or_else(|e| panic!("{}: {e}", path.display()));
            let mut s = session(engine, &config_from(profile));
            let mut differ = Vec::new();
            for line in expected.lines().filter(|l| !l.starts_with('#') && !l.is_empty()) {
                let (latin, want) = line.split_once('\t').unwrap_or((line, ""));
                let got = first(&mut s, latin, &NoUser);
                if got != want {
                    differ.push(format!("{latin}: {got} (Mac: {want})"));
                }
                checked += 1;
            }
            assert!(differ.is_empty(), "{list}: {}", differ.join(", "));
        }
        assert_eq!(checked, 182 + 60 + 59);
    }

    #[test]
    fn learning_a_plain_space_is_a_light_vote_and_a_pick_is_a_choice() {
        let dir = tempdir("learn");
        let store = UserStore::open(&dir, false).unwrap();
        // "9dim" read as قدم first; the user commits the first word with Space: no sticky choice.
        assert_eq!(record_commit(&store, "9dim", "قدم", 0, false, Some("قدم")), 1);
        assert_eq!(store.sticky("9dim"), None);
        assert!(store.usr("9dim", "قدم") > 0.0);
        // Then picks the second word: a choice, the first word turned down.
        // A choice and the first word turned down: two journal records.
        assert_eq!(record_commit(&store, "9dim", "قديم", 1, false, Some("قدم")), 2);
        assert_eq!(store.sticky("9dim").as_deref(), Some("قديم"));
        assert_eq!(store.rejected("9dim"), vec!["قدم".to_string()]);
        // The Latin kept with Esc is a choice too, even when it is the only candidate.
        record_commit(&store, "hello", RAW_LATIN, 0, false, Some(RAW_LATIN));
        assert_eq!(store.sticky("hello").as_deref(), Some(RAW_LATIN));
        // A word finished in the tashkeel editor is a choice.
        record_commit(&store, "shukran", "شكراً", 0, true, Some("شكراً"));
        assert_eq!(store.sticky("shukran").as_deref(), Some("شكراً"));
        drop(store);
        let _ = std::fs::remove_dir_all(&dir);
    }

    const SAMPLE: &str = "latin\tarabic\tkind\tdialects\n\
        9dim\tقديم\tword\tMAG\n\
        blablaz\tبلابلاز\tname\tall\n";

    #[test]
    fn default_words_and_a_base_profile_rank_under_personal_learning() {
        let Some(engine) = engine() else { return };
        let dir = tempdir("layers");
        let store = UserStore::open(&dir.join("user"), false).unwrap();
        let mut words = DefaultWords::from_text(SAMPLE);
        assert_eq!(words.counts(), (1, 1));
        let mut s = session(engine, &config_from(None));
        assert!(words.apply(&store, &s.dialect()));
        assert!(!words.apply(&store, &s.dialect()), "built once per dialect");
        assert_eq!(first(&mut s, "9dim", &store), "قديم");
        assert_eq!(first(&mut s, "blablaz", &store), "بلابلاز");
        // In standard Arabic only the rows for every dialect apply.
        let msa = config_from(Some("[dialect]\nprofile = \"MSA\"\n"));
        s.set_settings(msa.to_engine_settings());
        assert!(words.apply(&store, &s.dialect()));
        assert_ne!(first(&mut s, "9dim", &store), "قديم");
        assert_eq!(first(&mut s, "blablaz", &store), "بلابلاز");
        // A base profile in the user folder wins over the list; personal learning over both.
        s.set_settings(config_from(None).to_engine_settings());
        words.apply(&store, &s.dialect());
        std::fs::write(
            dir.join("user/base.kanmli"),
            "Kanmli writing profile\t1\n9dim\tقدم\tchosen\t1\n",
        )
        .unwrap();
        assert_eq!(load_base(&store, &dir.join("user")), 1);
        assert_eq!(first(&mut s, "9dim", &store), "قدم");
        record_commit(&store, "9dim", "قديم", 1, false, Some("قدم"));
        assert_eq!(first(&mut s, "9dim", &store), "قديم");
        drop(store);
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn the_word_list_is_found_in_the_install_folder() {
        let dll = Path::new("C:/Program Files/Kanmli/x64/t3a_tip.dll");
        let c = words_candidates(Some(dll), Path::new("C:/Program Files/Kanmli"));
        assert_eq!(c[0], Path::new("C:/Program Files/Kanmli/x64").join(WORDS_FILE_NAME));
        assert_eq!(c[1], Path::new("C:/Program Files/Kanmli").join(WORDS_FILE_NAME));
        assert!(DefaultWords::load(&[PathBuf::from("/nonexistent")]).counts() == (0, 0));
    }
}
