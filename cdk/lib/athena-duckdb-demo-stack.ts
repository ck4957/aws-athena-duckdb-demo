import * as cdk from 'aws-cdk-lib';
import * as athena from 'aws-cdk-lib/aws-athena';
import * as glue from 'aws-cdk-lib/aws-glue';
import * as iam from 'aws-cdk-lib/aws-iam';
import * as s3 from 'aws-cdk-lib/aws-s3';
import { Construct } from 'constructs';

export interface AthenaDuckDbDemoStackProps extends cdk.StackProps {
  /**
   * Whether to provision the Athena DuckDB workgroup in CDK.
   * Set `-c createWorkgroup=false` if you want to create `duckdb-demo-wg`
   * manually in the AWS Console first.
   */
  readonly createWorkgroup?: boolean;
  readonly workgroupName?: string;
  readonly databaseName?: string;
  readonly tableName?: string;
}

export class AthenaDuckDbDemoStack extends cdk.Stack {
  constructor(scope: Construct, id: string, props: AthenaDuckDbDemoStackProps = {}) {
    super(scope, id, props);

    const createWorkgroup = props.createWorkgroup ?? true;
    const workgroupName = props.workgroupName ?? 'duckdb-demo-wg';
    const databaseName = props.databaseName ?? 'demo_db';
    const tableName = props.tableName ?? 'orders_parquet';

    // 1. S3 Bucket for Parquet dataset (auto-cleaned on `cdk destroy`)
    const dataBucket = new s3.Bucket(this, 'DemoDataBucket', {
      bucketName: `athena-duckdb-demo-${this.account}-${this.region}`,
      encryption: s3.BucketEncryption.S3_MANAGED,
      blockPublicAccess: s3.BlockPublicAccess.BLOCK_ALL,
      enforceSSL: true,
      removalPolicy: cdk.RemovalPolicy.DESTROY,
      autoDeleteObjects: true,
    });

    // 2. AWS Glue Data Catalog Database
    const glueDatabase = new glue.CfnDatabase(this, 'DemoGlueDatabase', {
      catalogId: this.account,
      databaseInput: {
        name: databaseName,
        description: 'Demo database for AWS Athena + DuckDB local-to-cloud SQL',
      },
    });

    // 3. AWS Glue External Parquet Table
    const glueTable = new glue.CfnTable(this, 'OrdersParquetTable', {
      catalogId: this.account,
      databaseName,
      tableInput: {
        name: tableName,
        tableType: 'EXTERNAL_TABLE',
        parameters: {
          classification: 'parquet',
        },
        storageDescriptor: {
          columns: [
            { name: 'order_id', type: 'bigint' },
            { name: 'store_id', type: 'bigint' },
            { name: 'order_date', type: 'date' },
            { name: 'amount', type: 'double' },
            { name: 'status', type: 'string' },
          ],
          location: `s3://${dataBucket.bucketName}/${tableName}/`,
          inputFormat: 'org.apache.hadoop.hive.ql.io.parquet.MapredParquetInputFormat',
          outputFormat: 'org.apache.hadoop.hive.ql.io.parquet.MapredParquetOutputFormat',
          serdeInfo: {
            serializationLibrary: 'org.apache.hadoop.hive.ql.io.parquet.serde.ParquetHiveSerDe',
          },
        },
      },
    });
    glueTable.addResourceDependency(glueDatabase);

    // 4. Amazon Athena Workgroup configured for DuckDB (Preview) + Managed Query Results
    if (createWorkgroup) {
      const wg = new athena.CfnWorkGroup(this, 'DuckDbWorkGroup', {
        name: workgroupName,
        description: 'DuckDB engine preview workgroup for local-to-cloud SQL demo',
        recursiveDeleteOption: true,
        workGroupConfiguration: {
          enforceWorkGroupConfiguration: true,
          engineVersion: {
            selectedEngineVersion: 'DuckDB',
          },
        },
      });
      // Enable Managed Query Results (Arrow streaming) via CloudFormation property override
      // so it works cleanly across CDK versions while DuckDB engine is in Preview.
      wg.addPropertyOverride('WorkGroupConfiguration.ManagedQueryResultsConfiguration', {
        Enabled: true,
      });
    }

    // 5. Least-Privilege IAM Managed Policy scoped to this demo bucket & Glue/Athena
    const demoPolicy = new iam.ManagedPolicy(this, 'AthenaDuckDbDemoPolicy', {
      managedPolicyName: `AthenaDuckDbDemoAccess-${this.region}`,
      description: 'Least-privilege policy for querying demo_db via Athena DuckDB',
      statements: [
        new iam.PolicyStatement({
          sid: 'AthenaDuckDBWorkgroupAccess',
          actions: [
            'athena:StartQueryExecution',
            'athena:StopQueryExecution',
            'athena:GetQueryExecution',
            'athena:GetQueryResults',
            'athena:GetQueryResultsStream',
            'athena:GetWorkGroup',
            'athena:ListWorkGroups',
            'athena:ListDataCatalogs',
            'athena:ListDatabases',
            'athena:ListTableMetadata',
            'athena:GetTableMetadata',
          ],
          resources: ['*'],
        }),
        new iam.PolicyStatement({
          sid: 'GlueDataCatalogReadAccess',
          actions: [
            'glue:GetDatabase',
            'glue:GetDatabases',
            'glue:GetTable',
            'glue:GetTables',
            'glue:GetPartitions',
          ],
          resources: ['*'],
        }),
        new iam.PolicyStatement({
          sid: 'S3DemoBucketReadAccess',
          actions: ['s3:GetObject', 's3:ListBucket', 's3:GetBucketLocation'],
          resources: [dataBucket.bucketArn, `${dataBucket.bucketArn}/*`],
        }),
      ],
    });

    // Stack Outputs
    new cdk.CfnOutput(this, 'DemoBucketName', {
      value: dataBucket.bucketName,
      description: 'S3 bucket holding the orders_parquet dataset',
    });
    new cdk.CfnOutput(this, 'GlueDatabaseName', {
      value: databaseName,
    });
    new cdk.CfnOutput(this, 'GlueTableName', {
      value: tableName,
    });
    new cdk.CfnOutput(this, 'AthenaWorkGroupName', {
      value: workgroupName,
    });
    new cdk.CfnOutput(this, 'DemoPolicyArn', {
      value: demoPolicy.managedPolicyArn,
    });
  }
}
