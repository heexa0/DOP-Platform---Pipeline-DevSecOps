# Policy as Code - durcissement runtime des conteneurs (CIS Docker Benchmark 5.x, NF-03)
package compose

import rego.v1

# Services applicatifs soumis au durcissement (redis : image officielle avec volume d'ecriture, exclu).
hardened_exempt := {"redis"}

deny contains msg if {
	some name, svc in input.services
	not name in hardened_exempt
	not "ALL" in svc.cap_drop
	msg := sprintf("Le service '%s' doit faire cap_drop: [ALL] (CIS 5.3)", [name])
}

deny contains msg if {
	some name, svc in input.services
	not name in hardened_exempt
	not no_new_privileges(svc)
	msg := sprintf("Le service '%s' doit definir security_opt: no-new-privileges:true (CIS 5.25)", [name])
}

deny contains msg if {
	some name, svc in input.services
	not name in hardened_exempt
	not svc.read_only
	msg := sprintf("Le service '%s' doit etre en read_only: true (systeme de fichiers racine immuable)", [name])
}

deny contains msg if {
	some name, svc in input.services
	not name in hardened_exempt
	not svc.mem_limit
	msg := sprintf("Le service '%s' doit definir mem_limit (CIS 5.10)", [name])
}

no_new_privileges(svc) if {
	some opt in svc.security_opt
	opt == "no-new-privileges:true"
}
