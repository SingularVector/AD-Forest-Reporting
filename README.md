# AD Forest Reporting

PowerShell tools for Active Directory forest inventory and health reporting.

AD Forest Reporting starts with a read-only inventory of an existing Active Directory Domain Services forest. The first deliverable will collect the details an engineer needs for a handover or migration and produce a standalone HTML report plus a structured JSON snapshot.

## First milestone

- Discover the forest from an explicitly specified domain controller.
- Record the forest and domain functional levels, sites, domain controllers, global catalogs, and FSMO role holders.
- Query each domain explicitly and identify any domain the collector could not query.
- Render HTML from the JSON snapshot so the report can be regenerated without another connection to Active Directory.

An inventory describes the topology and role assignments. Future health reports will collect separate evidence for questions about replication and DNS.

## Design

Keep inventory collection and HTML rendering separate. The proposed first entry points are:

| Command | Purpose |
| --- | --- |
| `Get-ADForestInventory.ps1` | Collect inventory and write the JSON snapshot. |
| `Export-ADForestInventoryReport.ps1` | Read the snapshot and write a standalone HTML report. |

The JSON snapshot is the interface between the two scripts. Keep the entry points thin and extract shared PowerShell functions into a private module when the inventory and first health check need the same discovery or error-handling code. The collection command will require the ActiveDirectory module and directory read access. The renderer will work offline from a saved snapshot.

## Status

The project is at the design stage. The first implementation will be checked with a synthetic two-domain snapshot and then against a lab forest, including a run where a domain cannot be reached.

## License

Released under the [MIT License](LICENSE).
