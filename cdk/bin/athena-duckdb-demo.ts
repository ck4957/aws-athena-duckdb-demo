#!/usr/bin/env node
import * as cdk from 'aws-cdk-lib';
import { AthenaDuckDbDemoStack } from '../lib/athena-duckdb-demo-stack';

const app = new cdk.App();

const createWorkgroupRaw = app.node.tryGetContext('createWorkgroup');
const createWorkgroup =
  createWorkgroupRaw === undefined ? true : String(createWorkgroupRaw) !== 'false';

new AthenaDuckDbDemoStack(app, 'AthenaDuckDbDemoStack', {
  env: {
    account: process.env.CDK_DEFAULT_ACCOUNT,
    region: process.env.CDK_DEFAULT_REGION ?? 'us-east-1',
  },
  createWorkgroup,
  description:
    'Demo S3 bucket, Glue Data Catalog table, Athena DuckDB Preview workgroup, and least-privilege IAM policy.',
});
