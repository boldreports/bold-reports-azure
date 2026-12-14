"""Load Salesforce objects using a DataHub-managed OAuth access token."""

import dlt
from simple_salesforce import Salesforce


SALESFORCE_INSTANCE_URL = __SALESFORCE_INSTANCE_URL__
SALESFORCE_ACCESS_TOKEN = __SALESFORCE_ACCESS_TOKEN__
SALESFORCE_OBJECTS = __SALESFORCE_OBJECTS__


def records_for_object(sf: Salesforce, object_name: str):
    """Yield all records for one Salesforce object."""
    salesforce_object = getattr(sf, object_name)
    fields = [
        field["name"]
        for field in salesforce_object.describe()["fields"]
        if not field.get("deprecatedAndHidden", False)
    ]
    query = f"SELECT {', '.join(fields)} FROM {object_name}"

    for record in sf.query_all_iter(query):
        record.pop("attributes", None)
        yield record


def load() -> None:
    sf = Salesforce(instance_url=SALESFORCE_INSTANCE_URL, session_id=SALESFORCE_ACCESS_TOKEN)
    pipeline = dlt.pipeline(
        pipeline_name=__PIPELINE_NAME__,
        destination=__DESTINATION__,
        staging=__STAGING__,
        dataset_name=__DATASET_NAME__,
    )
    resources = [
        dlt.resource(
            records_for_object(sf, object_name),
            name=object_name.lower(),
            write_disposition="replace",
        )
        for object_name in SALESFORCE_OBJECTS
    ]
    load_info = pipeline.run(resources)
    print(load_info)


if __name__ == "__main__":
    load()
