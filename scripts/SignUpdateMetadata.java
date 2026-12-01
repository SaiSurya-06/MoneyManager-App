import java.nio.file.Files;
import java.nio.file.Path;
import java.security.KeyStore;
import java.security.PrivateKey;
import java.security.Signature;
import java.util.Arrays;

class SignUpdateMetadata {
    public static void main(String[] args) throws Exception {
        if (args.length != 2) throw new IllegalArgumentException("Expected metadata and signature paths");
        var storePassword = System.getenv("RELEASE_STORE_PASSWORD").toCharArray();
        var keyPassword = System.getenv("RELEASE_KEY_PASSWORD").toCharArray();
        try {
            var store = KeyStore.getInstance(Path.of(System.getenv("RELEASE_KEYSTORE_PATH")).toFile(), storePassword);
            var alias = System.getenv("RELEASE_KEY_ALIAS");
            var key = (PrivateKey) store.getKey(alias, keyPassword);
            var signer = Signature.getInstance(switch (key.getAlgorithm()) {
                case "RSA" -> "SHA256withRSA";
                case "EC" -> "SHA256withECDSA";
                default -> throw new IllegalArgumentException("Unsupported release signing algorithm");
            });
            var metadata = Files.readAllBytes(Path.of(args[0]));
            signer.initSign(key);
            signer.update(metadata);
            var signature = signer.sign();
            signer.initVerify(store.getCertificate(alias));
            signer.update(metadata);
            if (!signer.verify(signature)) throw new IllegalStateException("Metadata signature verification failed");
            Files.write(Path.of(args[1]), signature);
        } finally {
            Arrays.fill(storePassword, '\0');
            Arrays.fill(keyPassword, '\0');
        }
    }
}
