#!/bin/bash
psql -U postgres_admin -c "CREATE USER zitadel WITH PASSWORD 'zitadel-secret';"
psql -U postgres_admin -c "CREATE DATABASE zitadel OWNER zitadel;"
psql -U postgres_admin -c "CREATE USER pdfwyvern WITH PASSWORD 'secret';"
psql -U postgres_admin -c "CREATE DATABASE pdfwyvern OWNER pdfwyvern;"