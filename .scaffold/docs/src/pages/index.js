import React from 'react';
import { Redirect } from '@docusaurus/router';
import useDocusaurusContext from '@docusaurus/useDocusaurusContext';

// Handles '/' in the development server and in client-side navigation. A build
// replaces the HTML of this page through 'scripts/redirects.js'.
export default function Home() {
  const { siteConfig } = useDocusaurusContext();

  return <Redirect to={siteConfig.customFields.homePath} />;
}
