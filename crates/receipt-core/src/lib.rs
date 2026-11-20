//! Shared receipt domain used by every Dato Receipt app.
//!
//! Holds the platform-independent parts: the receipt and scan model, the rules
//! that decide whether a scan is good enough to throw the paper away, and
//! content fingerprints. Platform apps (the in-car box, Android) depend on this
//! crate; it depends on no hardware, network or storage.
