"""Response structure validation and schema drift detection for verified KRÉTA endpoints."""

from dataclasses import dataclass, field
from typing import Any, Dict, List, Optional, Set, Tuple, Type, Union

TypeSpec = Union[Type[Any], Tuple[Type[Any], ...]]


@dataclass
class SchemaValidationResult:
    endpoint: str
    valid: bool
    missing_required: List[str] = field(default_factory=list)
    type_mismatches: List[str] = field(default_factory=list)
    unexpected_fields: List[str] = field(default_factory=list)
    notes: List[str] = field(default_factory=list)

    def to_dict(self) -> Dict[str, Any]:
        return {
            "endpoint": self.endpoint,
            "valid": self.valid,
            "missing_required": self.missing_required,
            "type_mismatches": self.type_mismatches,
            "unexpected_fields": self.unexpected_fields,
            "notes": self.notes,
        }


def _check_type(value: Any, expected: TypeSpec, nullable: bool = False) -> bool:
    if value is None:
        return nullable
    # In Python bool is a subclass of int; keep them strictly separate
    if expected is int or (isinstance(expected, tuple) and int in expected and bool not in expected):
        if isinstance(value, bool):
            return False
    return isinstance(value, expected)


def validate_object(
    endpoint: str,
    payload: Any,
    required_fields: Dict[str, TypeSpec],
    optional_fields: Optional[Dict[str, TypeSpec]] = None,
    allow_extra_warn: bool = True,
) -> SchemaValidationResult:
    optional_fields = optional_fields or {}
    if not isinstance(payload, dict):
        return SchemaValidationResult(
            endpoint=endpoint,
            valid=False,
            type_mismatches=[f"root: expected dict, got {type(payload).__name__}"],
        )

    missing: List[str] = []
    mismatches: List[str] = []
    unexpected: List[str] = []

    for key, typ in required_fields.items():
        if key not in payload:
            missing.append(key)
        elif not _check_type(payload[key], typ, nullable=False):
            mismatches.append(f"{key}: expected {typ}, got {type(payload[key]).__name__}")

    for key, typ in optional_fields.items():
        if key in payload and payload[key] is not None:
            if not _check_type(payload[key], typ, nullable=True):
                mismatches.append(f"{key}: expected optional {typ}, got {type(payload[key]).__name__}")

    if allow_extra_warn:
        known: Set[str] = set(required_fields.keys()) | set(optional_fields.keys())
        for key in sorted(payload.keys()):
            if key not in known:
                unexpected.append(key)

    return SchemaValidationResult(
        endpoint=endpoint,
        valid=(len(missing) == 0 and len(mismatches) == 0),
        missing_required=missing,
        type_mismatches=mismatches,
        unexpected_fields=unexpected,
    )


def validate_kendo_grid(
    endpoint: str,
    payload: Any,
    item_required: Dict[str, TypeSpec],
    item_optional: Optional[Dict[str, TypeSpec]] = None,
) -> SchemaValidationResult:
    envelope = validate_object(
        endpoint=endpoint,
        payload=payload,
        required_fields={"Data": list, "Total": int},
        optional_fields={"AggregateResults": (list, dict), "Errors": (list, dict, str)},
        allow_extra_warn=True,
    )
    if not envelope.valid:
        return envelope

    if payload.get("Errors") is not None:
        envelope.valid = False
        envelope.notes.append(f"Kendo grid returned Errors: {payload['Errors']!r}")
        return envelope

    data_items = payload.get("Data", [])
    if not data_items:
        envelope.notes.append("Data array is empty; item schema not exercised.")
        return envelope

    for idx, item in enumerate(data_items):
        res = validate_object(
            endpoint=f"{endpoint}[Data.{idx}]",
            payload=item,
            required_fields=item_required,
            optional_fields=item_optional,
            allow_extra_warn=True,
        )
        if not res.valid:
            envelope.valid = False
            envelope.missing_required.extend(f"Data[{idx}].{m}" for m in res.missing_required)
            envelope.type_mismatches.extend(f"Data[{idx}].{m}" for m in res.type_mismatches)
        for u in res.unexpected_fields:
            if u not in envelope.unexpected_fields:
                envelope.unexpected_fields.append(u)

    return envelope


def validate_array(
    endpoint: str,
    payload: Any,
    item_required: Dict[str, TypeSpec],
    item_optional: Optional[Dict[str, TypeSpec]] = None,
) -> SchemaValidationResult:
    if not isinstance(payload, list):
        return SchemaValidationResult(
            endpoint=endpoint,
            valid=False,
            type_mismatches=[f"root: expected list, got {type(payload).__name__}"],
        )
    result = SchemaValidationResult(endpoint=endpoint, valid=True)
    if not payload:
        result.notes.append("Array is empty; item schema not exercised.")
        return result

    for idx, item in enumerate(payload):
        res = validate_object(
            endpoint=f"{endpoint}[{idx}]",
            payload=item,
            required_fields=item_required,
            optional_fields=item_optional,
            allow_extra_warn=True,
        )
        if not res.valid:
            result.valid = False
            result.missing_required.extend(f"[{idx}].{m}" for m in res.missing_required)
            result.type_mismatches.extend(f"[{idx}].{m}" for m in res.type_mismatches)
        for u in res.unexpected_fields:
            if u not in result.unexpected_fields:
                result.unexpected_fields.append(u)
    return result


# Verified endpoint schemas derived directly from api-docs/data-models.md
SCHEMAS: Dict[str, Dict[str, Any]] = {
    "layout_information": {
        "kind": "object",
        "required": {"OrganizationName": str, "HomePageUrl": str, "UserMenu": dict},
        "optional": {},
    },
    "school_weeks": {
        "kind": "array",
        "required": {"Value": str, "Text": str, "IsSelected": bool},
        "optional": {"GroupName": str},
    },
    "timetable": {
        "kind": "array",
        "required": {
            "id": int,
            "datum": str,
            "start": str,
            "end": str,
            "oraType": int,
            "isElmaradt": bool,
            "hasHaziFeladat": bool,
            "hasBejelentettSzamonkeres": bool,
        },
        "optional": {
            "Tantargy": str,
            "TantargyKategoria": str,
            "TantargyKategoriaId": int,
            "Tema": str,
            "title": str,
            "oraszam": str,
            "hanyadikora": int,
            "hetirend": str,
            "color": str,
            "colorEnum": int,
            "colorRightLine": str,
            "borderColor": str,
            "borderStyle": str,
            "CsengetesiRendId": int,
            "DisplayTime": bool,
            "allDay": bool,
            "helyettesitesId": int,
            "helyettesitoId": int,
            "SzervezetTipusId": int,
            "maxNapiOraszam": int,
            "OraErvenyessegKezdete": str,
            "OraErvenyessegVege": str,
            "OraKezdete": str,
            "OraVege": str,
            "orarendViewStart": str,
            "orarendViewEnd": str,
            "text": str,
            "textColor": str,
            "textLineThrough": bool,
            "BejelentettSzamonkeresContent": str,
            "BejelentettSzamonkeresIdList": list,
            "IsHaziFeladatKesz": bool,
            "IsHaziFeladatLejart": bool,
            "KozpontiOraGroupId": int,
            "KozpontilagToroltOraGroupId": int,
            "Torolt": bool,
            "OnlineOra": bool,
            "UseCalendarTooltip": bool,
            "TooltipMsg": str,
            "IsDigitalisOra": bool,
            "DigitalisEszkozTipus": str,
            "DigitalisPlatformTipus": str,
            "DigitalisTamogatoEszkozTipusList": list,
        },
    },
    "lessons_grid": {
        "kind": "kendo",
        "required": {"ID": int, "Datum": str, "TargyNev": str, "TanarNev": str, "OraSorsz": int},
        "optional": {
            "rnum_": int,
            "OsztCsop": int,
            "OsztCsopNev": str,
            "Evfolyam": int,
            "CsopTip": int,
            "Fogl": int,
            "Targy": int,
            "Tanar": int,
            "TanarNevElotagNelkul": str,
            "Hely": int,
            "HelyNev": str,
            "Tema": str,
            "HetNapja": int,
            "HetNapja_DNAME": str,
            "CsopTip_DNAME": str,
            "Evfolyam_DNAME": str,
        },
    },
    "grades_summary": {
        "kind": "kendo",
        "required": {
            "ID": int,
            "TanuloId": int,
            "TantargyId": int,
            "TantargyNev": str,
            "IsJegyekAtlagaMegjelenik": bool,
            "TantargyIsTanulmanyiAtlagbaNemSzamit": bool,
        },
        "optional": {
            "Atlag": (int, float),
            "AtlagSzazalek": (int, float),
            "OsztalyAtlag": (int, float),
            "Datum": str,
            "Szeptember": str,
            "Oktober": str,
            "November": str,
            "December": str,
            "JanuarI": str,
            "I": str,
            "JanuarII": str,
            "Februar": str,
            "Marcius": str,
            "Aprilis": str,
            "Majus": str,
            "Junius": str,
            "Julius": str,
            "Augusztus": str,
            "II": str,
            "Szeptember_HaviAtlag": str,
            "Oktober_HaviAtlag": str,
            "November_HaviAtlag": str,
            "December_HaviAtlag": str,
            "JanuarI_HaviAtlag": str,
            "I_HaviAtlag": str,
            "JanuarII_HaviAtlag": str,
            "Februar_HaviAtlag": str,
            "Marcius_HaviAtlag": str,
            "Aprilis_HaviAtlag": str,
            "Majus_HaviAtlag": str,
            "Junius_HaviAtlag": str,
            "Julius_HaviAtlag": str,
            "Augusztus_HaviAtlag": str,
            "II_HaviAtlag": str,
            "Szeptember_HaviSzazalekAtlag": str,
            "Oktober_HaviSzazalekAtlag": str,
            "November_HaviSzazalekAtlag": str,
            "December_HaviSzazalekAtlag": str,
        },
    },
    "grades_detail": {
        "kind": "kendo",
        "required": {"ID": int, "Datum": str, "RogzitesDatum": str, "TipusId": int, "TanuloId": int},
        "optional": {
            "UtolsoMentesDatum": str,
            "IsErtesitesElkuldve": str,
            "TanoraId": int,
            "ErtekelesOsztalyzatId": int,
            "ErtekelesSzoveg": str,
            "ErtekelesSzovegFormazott": str,
            "ErtekelesSzovegRovidNev": str,
            "ErtekelesSzazalek": (int, float),
            "ErtekelesModId": int,
            "ErtekelesTema": str,
            "MagatartasOsztalyzatId": int,
            "IsMagatartasSzorgalom": str,
            "Created": str,
            "Torolt": str,
            "Suly": int,
            "ErtekeloNyomtatasiNev": str,
            "TantargyKategoriaId": int,
            "Modosithato": str,
            "TipusId_DNAME": str,
            "ErtekelesModId_DNAME": str,
            "ErtekelesOsztalyzatId_DNAME": str,
            "IsMagatartasSzorgalom_BOOL": bool,
            "Torolt_BOOL": bool,
            "Modosithato_BOOL": bool,
            "ModosithatoByNaplozaras": bool,
            "TanuloErtekelesText": str,
        },
    },
    "exams_grid": {
        "kind": "kendo",
        "required": {
            "ID": str,
            "SzamonkeresDatuma": str,
            "TargyNev": str,
            "TanarNev": str,
            "BejelentesDatuma": str,
        },
        "optional": {
            "HetNapjaNev": str,
            "HetNapjaId": int,
            "Oraszam": int,
            "OsztalyNev": str,
            "ErtekelesModNev": str,
            "SzamonkeresMegnevezes": str,
        },
    },
    "homework_grid": {
        "kind": "kendo",
        "required": {},
        "optional": {
            "TantargyId": int,
            "EventId": int,
            "TantargyNev": str,
            "TanarNeve": str,
            "HaziFeladatSzoveg": str,
            "HaziFeladatTenylegesRogzitesDatuma": str,
            "HaziFeladatHatarido": str,
        },
    },
    "absences_grid": {
        "kind": "kendo",
        "required": {
            "ID": int,
            "MulasztasDatum": str,
            "RogzitesDatum": str,
            "MulasztasTipus": int,
            "MulasztasTipus_DNAME": str,
            "Igazolt_BOOL": bool,
        },
        "optional": {
            "rnum_": int,
            "Igazolt": str,
            "Perc": int,
            "IgazolasTipus": int,
            "Megjegyzes": str,
            "TanitasiOraId": int,
            "Oraszam": int,
            "Tema": str,
            "IsTanorankivuliFoglalkozas": str,
            "HelyettesitesTipusa": str,
            "TanitasiOraKezdete": str,
            "TanitasiOraVege": str,
            "OsztalyCsoportId": int,
            "TanarId": int,
            "TanarNeve": str,
            "HelyettesitoTanarId": int,
            "HelyettesitoTanarNeve": str,
            "TantargyId": int,
            "Targy": str,
            "TantargyKategoria": int,
            "SzervezetTipusId": int,
            "TanoraiCeluMulasztas": str,
            "IgazolasTipus_DNAME": str,
            "TantargyKategoria_DNAME": str,
            "Igazolt_BNAME": str,
            "TanoraiCeluMulasztas_BOOL": bool,
            "TanoraiCeluMulasztas_BNAME": str,
        },
    },
    "notes_grid": {
        "kind": "kendo",
        "required": {"ID": int, "Datum": str, "Tipus": int, "Tipus_DNAME": str},
        "optional": {
            "Tanar": str,
            "TanarElotagNelkul": str,
            "TanuloId": int,
            "Tartalom": str,
            "TartalomWeb": str,
            "Megjegyzes": str,
            "SzervezetTipusId": int,
            "KeszitesDatuma": str,
            "Cim": str,
            "OsztalyCsoportId": int,
        },
    },
    "noticeboard_more": {
        "kind": "object",
        "required": {"FaliujsagElemek": list, "ItemCount": int},
        "optional": {
            "LegutobbiErtekelesek": list,
            "LegutobbiMulasztasok": list,
            "LegutobbiFeljegyzesek": list,
            "LegutobbiBejelentettSzamonkeresek": list,
        },
    },
    "institution_locations": {
        "kind": "kendo",
        "required": {"ID": int, "Nev": str},
        "optional": {
            "rnum_": int,
            "Iranyitoszam": str,
            "Tagintezmeny": str,
            "Varos": str,
            "Telefon": str,
            "Email": str,
            "TagintezmenyiKod": str,
            "Szekhely": str,
            "MukodesiHelyAzonosito": str,
            "C_MUKODESIHELYTIPUSA": int,
            "C_MUKODESIHELYTIPUSA_DNAME": str,
            "Tagintezmeny_BOOL": bool,
            "Tagintezmeny_BNAME": str,
            "Szekhely_BOOL": bool,
            "Szekhely_BNAME": str,
        },
    },
    "bff_user": {
        "kind": "array",
        "required": {"type": str, "value": str},
        "optional": {"valueType": str},
    },
    "bff_institution": {
        "kind": "object",
        "required": {"azonosito": int, "kretaIntezmenyAzonosito": str, "nev": str},
        "optional": {
            "omAzonosito": str,
            "tankeruletNeve": str,
            "intezmenyCim": str,
            "penztarjelentesAzonositoElotag": str,
            "isAltalanos": bool,
            "isKozepfoku": bool,
            "isSzeusz": bool,
            "ertesitesiEmailCim": str,
            "IsUzenetKezelesElerheto": bool,
            "IsRFIDIntezmeny": bool,
            "tagozatLista": list,
            "isPcFood": bool,
            "etkezesSzamlazoRendszerTipus": str,
            "isEtkezesJutalekElszamolas": bool,
            "isSzamlaKikuldesValaszthato": bool,
            "isEtkezesUgyintezoiEgyenlegatvezetesEngedelyezett": bool,
        },
    },
    "bff_messages_inbox": {
        "kind": "object",
        "required": {
            "items": list,
            "pageSize": int,
            "pageNumber": int,
            "totalPages": int,
            "totalCount": int,
        },
        "optional": {"sortBy": str, "sortOrder": str},
    },
}


def validate_endpoint_payload(schema_name: str, payload: Any) -> SchemaValidationResult:
    spec = SCHEMAS[schema_name]
    kind = spec["kind"]
    if kind == "object":
        res = validate_object(schema_name, payload, spec["required"], spec["optional"])
        if schema_name == "bff_messages_inbox" and res.valid and payload.get("items"):
            item_res = validate_array(
                f"{schema_name}.items",
                payload["items"],
                {
                    "azonosito": int,
                    "uzenetAzonosito": int,
                    "uzenetKuldesDatum": str,
                    "uzenetFeladoNev": str,
                    "uzenetTargy": str,
                    "hasCsatolmany": bool,
                    "isElolvasva": bool,
                },
                {"uzenetFeladoTitulus": str},
            )
            if not item_res.valid:
                res.valid = False
                res.missing_required.extend(item_res.missing_required)
                res.type_mismatches.extend(item_res.type_mismatches)
            res.unexpected_fields.extend(item_res.unexpected_fields)
        return res
    if kind == "array":
        return validate_array(schema_name, payload, spec["required"], spec["optional"])
    if kind == "kendo":
        return validate_kendo_grid(schema_name, payload, spec["required"], spec["optional"])
    raise ValueError(f"Unknown schema kind: {kind}")
