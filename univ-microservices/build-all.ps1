# Construit les 6 images, chacune depuis SON dossier (contexte autonome)
foreach ($s in "discovery","config","catalogue","commande","paiement","gateway") {
    docker build -t "$s-service:1.0" "./$s-service"
}
docker images | Select-String "service"
