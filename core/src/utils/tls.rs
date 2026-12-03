use reqwest::{Client, ClientBuilder};
use rustls::{ClientConfig, RootCertStore, crypto::CryptoProvider};

pub(crate) fn http_client_builder(allow_insecure: bool) -> ClientBuilder {
    if CryptoProvider::get_default().is_none() {
        let _ = rustls::crypto::ring::default_provider().install_default();
    }

    let builder = Client::builder();
    if allow_insecure {
        return builder.tls_danger_accept_invalid_certs(true);
    }

    // Keep the bundled roots used by reqwest 0.12, including on Android where
    // the platform verifier would need JNI initialization.
    let roots = RootCertStore::from_iter(webpki_roots::TLS_SERVER_ROOTS.iter().cloned());
    let mut tls = ClientConfig::builder()
        .with_root_certificates(roots)
        .with_no_client_auth();
    tls.alpn_protocols = vec![b"h2".to_vec(), b"http/1.1".to_vec()];
    builder.tls_backend_preconfigured(tls)
}
