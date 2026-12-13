import Foundation
enum Bibliotheque { static func depart()->[Seance]{Sport.allCases.flatMap{sport in
let warm=Bloc(nom:"Échauffement",type:.echauffement,dureeSecondes:300),cool=Bloc(nom:"Retour au calme",type:.retour_calme,dureeSecondes:300)
let e30=Seance(sport:sport,nom:"Endurance 30",type:.continue,elements:[.bloc(Bloc(nom:"Endurance",type:.effort,dureeSecondes:1800))]);let e45=Seance(sport:sport,nom:"Endurance 45",type:.continue,elements:[.bloc(Bloc(nom:"Endurance",type:.effort,dureeSecondes:2700))])
let h8=Seance(sport:sport,nom:"HIIT 8 × 1/1",type:.hiit,elements:[.bloc(warm),.groupe(GroupeRepete(repetitions:8,blocs:[Bloc(nom:"Effort",type:.effort,dureeSecondes:60),Bloc(nom:"Récupération",type:.recup,dureeSecondes:60)])),.bloc(cool)])
let h4=Seance(sport:sport,nom:"HIIT 4 × 4/3",type:.hiit,elements:[.bloc(warm),.groupe(GroupeRepete(repetitions:4,blocs:[Bloc(nom:"Effort",type:.effort,dureeSecondes:240),Bloc(nom:"Récupération",type:.recup,dureeSecondes:180)])),.bloc(cool)])
let p=[(60,"Effort 1",TypeBloc.effort),(60,"Récupération 1",.recup),(120,"Effort 2",.effort),(120,"Récupération 2",.recup),(180,"Effort 3",.effort),(180,"Récupération 3",.recup),(120,"Effort 2",.effort),(120,"Récupération 2",.recup),(60,"Effort 1",.effort),(60,"Récupération 1",.recup)].map{ElementSeance.bloc(Bloc(nom:$0.1,type:$0.2,dureeSecondes:$0.0))}
let pyramid=Seance(sport:sport,nom:"Pyramide 1-2-3-2-1",type:.hiit,elements:[.bloc(warm)]+p+[.bloc(cool)])
return [e30,e45,h8,h4,pyramid]
}} }
