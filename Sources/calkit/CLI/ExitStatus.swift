import Darwin
import Foundation

/// Lancement par le harnais via LaunchServices (candidat du 11/12).
///
/// Commande du harnais : `open -n -W -g -a calkit.app --env CALKIT_CANAL=<dossier privé> --env CALKIT_ECHEANCE=<epoch> --args …`.
/// Avec elle, calkit est son propre processus responsable pour TCC : son autorisation Calendriers s'applique, pas celle de l'hôte T3.
/// `open` ne rend pas le code de l'app : calkit le transmet par le canal privé du lanceur.
///
/// Publication atomique, par CHEMIN :
/// - chaque trace s'écrit entière dans un fichier provisoire neuf (`.<nom>.<pid>`, O_EXCL, sans suivre de lien,
///   0600), puis apparaît d'un coup sous son nom par `renamex_np(…, RENAME_EXCL)` ;
/// - si le lanceur a fermé le canal (renommage du dossier) avant ce renommage, le chemin n'existe plus : la publication
///   échoue. Un descripteur déjà ouvert ne publie rien, puisque seul le renommage par chemin publie ;
/// - une trace publiée est donc toujours complète et toujours dans le dossier fermé que le lanceur relit.
///
/// Les traces :
/// - `pid` : « pid sec usec » (heure de démarrage du noyau). Elle est publiée AVANT toute action. Sans publication
///   réussie, calkit sort en 70, avant EventKit : aucune action sans trace observable ;
/// - `statut` : le code de sortie, publié par `exit` juste avant de sortir ;
/// - échéance absolue : vérifiée APRÈS la publication de `pid`. Passé `CALKIT_ECHEANCE`, calkit sort seul en 124, même
///   si le lanceur a disparu ; le lanceur ne signale l'instance que si son identité (pid + heure) correspond.
///
/// Le dossier du canal doit être un vrai dossier du compte, en 0700. Sans `CALKIT_CANAL` (usage manuel, Ghostty,
/// tests), rien ne change.
enum Lancement {
    static let canalVariable = "CALKIT_CANAL"
    static let echeanceVariable = "CALKIT_ECHEANCE"
    static var canal: String?

    static func demarrer() {
        let env = ProcessInfo.processInfo.environment
        guard let dossier = env[canalVariable] else { return }
        // Canal demandé mais absent, non privé, fermé ou déjà utilisé : aucune action, sortie avant tout accès à EventKit.
        guard dossier.hasPrefix("/"), dossierPrive(dossier), let debut = heureDeDemarrage() else { refuser() }
        canal = dossier
        guard publier("pid", "\(getpid()) \(debut.sec) \(debut.usec)\n") else { refuser() }
        if let brut = env[echeanceVariable], let echeance = Double(brut) {
            let reste = echeance - Date().timeIntervalSince1970
            if reste <= 0 { exit(124) }
            let t = Thread {
                Thread.sleep(forTimeInterval: reste)
                FileHandle.standardError.write("calkit : échéance du lanceur atteinte ; arrêt.\n".data(using: .utf8)!)
                exit(124)
            }
            t.start()
        }
    }

    static func refuser() -> Never {
        FileHandle.standardError.write("calkit : canal du lanceur invalide ; aucune action.\n".data(using: .utf8)!)
        Darwin.exit(70)
    }

    static func dossierPrive(_ chemin: String) -> Bool {
        var st = stat()
        guard lstat(chemin, &st) == 0 else { return false }
        return (st.st_mode & S_IFMT) == S_IFDIR && st.st_uid == getuid() && (st.st_mode & 0o077) == 0
    }

    static func heureDeDemarrage() -> (sec: Int, usec: Int)? {
        var info = kinfo_proc()
        var taille = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, 4, &info, &taille, nil, 0) == 0 else { return nil }
        let t = info.kp_proc.p_un.__p_starttime
        return (Int(t.tv_sec), Int(t.tv_usec))
    }

    /// Écrit `texte` entier dans un provisoire neuf, puis le publie sous `nom` par renommage exclusif, par chemin.
    /// Faux si le canal est absent ou fermé, si le nom existe déjà ou si l'écriture est incomplète.
    @discardableResult
    static func publier(_ nom: String, _ texte: String) -> Bool {
        guard let dossier = canal else { return false }
        let provisoire = dossier + "/." + nom + "." + String(getpid())
        let fd = Darwin.open(provisoire, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { return false }
        let n = texte.withCString { Darwin.write(fd, $0, strlen($0)) }
        Darwin.close(fd)
        guard n == texte.utf8.count, renamex_np(provisoire, dossier + "/" + nom, UInt32(RENAME_EXCL)) == 0 else {
            Darwin.unlink(provisoire)
            return false
        }
        return true
    }
}

/// Toutes les sorties de calkit passent par `exit` (main.swift et commandes) : cette fonction du module masque celle
/// de Darwin, vide les flux, publie le statut, puis sort avec le même code. Un arrêt brutal (signal, plantage)
/// ne publie rien : le lanceur rend alors un résultat incertain, jamais un succès.
func exit(_ code: Int32) -> Never {
    fflush(stdout)
    fflush(stderr)
    Lancement.publier("statut", "\(code)\n")
    Darwin.exit(code)
}
